#!/usr/bin/env node
"use strict";

// Contract: generation through the Haxe compile server (`haxe --wait` / `--connect`) writes the same crate
// as a cold compile, on every request. Reflaxe's default server cache re-lowers only the classes Haxe
// re-typed and keeps earlier output for the rest. This target's output and checks cover the whole crate
// (the crate root's `mod` list, Cargo.toml, the check that every saved Dynamic decision was used), so a
// partial rebuild fails ("saved Dynamic crossing ... was never consumed") or leaves stale crate-wide files.
// The library's hxml files set `-D reflaxe.disallow_build_cache_check`, and RustCompiler.filterTypes turns
// the partial rebuild off for projects whose hand-copied hxml lacks that define.
//
// The last part runs the same kind of sequence with incremental reuse on (`-D reflaxe_rust_incremental`,
// step 10a-4): units that did not change are not lowered, and their saved text, effects, reads and warnings
// are used. After every request the whole tree (with `effect_ledger.txt`, `facts_read_log.txt`,
// `rust-source-map.json` and the reports) and every compiler message must equal a cold compile's.
// The program uses the metal profile with `-D rust_debug_metal_raw`, and the helper class holds a raw Rust
// expression, so the helper's unit raises a warning while it is printed: a reused helper must show it again,
// in the same place among the main class's own raw-expression warning as in a cold compile. Four more
// classes with raw code (one an override) make the order of their warnings depend on the order units are
// lowered and printed in, which Haxe's module list changes between cached and freshly typed modules.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const net = require("node:net");
const os = require("node:os");
const path = require("node:path");
const { spawn, spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const compileTimeoutMs = 300_000;

function freePort() {
  return new Promise((resolve, reject) => {
    const server = net.createServer();
    server.on("error", reject);
    server.listen(0, "127.0.0.1", () => {
      const { port } = server.address();
      server.close(() => resolve(port));
    });
  });
}

async function waitForPort(port) {
  for (let attempt = 0; attempt < 300; attempt += 1) {
    const accepted = await new Promise((resolve) => {
      const socket = net.createConnection({ host: "127.0.0.1", port }, () => {
        socket.end();
        resolve(true);
      });
      socket.on("error", () => resolve(false));
    });
    if (accepted) return;
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  throw new Error(`compile server did not start on port ${port}`);
}

/** Every generated file by relative path; `_GeneratedFiles.json` without its per-request `id` counter. */
function outputTree(dir) {
  const files = {};
  const walk = (current) => {
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const full = path.join(current, entry.name);
      const relative = path.relative(dir, full);
      if (entry.isDirectory()) walk(full);
      else if (entry.name === "_GeneratedFiles.json") {
        const manifest = JSON.parse(fs.readFileSync(full, "utf8"));
        delete manifest.id;
        files[relative] = JSON.stringify(manifest);
      } else files[relative] = fs.readFileSync(full, "utf8");
    }
  };
  walk(dir);
  return files;
}

function compile(label, source, output, connect) {
  // Keep the define stable for the warm server. A stale report must never satisfy a new request.
  const report = path.join(path.dirname(output), "phase-times.txt");
  fs.writeFileSync(report, "");
  const args = [...connect, "-cp", source, "-lib", "reflaxe.rust", "-D", "rust_no_build",
    "-D", `rust_output=${output}`, "-D", `reflaxe_rust_phase_times=${report}`, "-main", "Main"];
  const result = spawnSync(haxe, args, { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${label} failed:\n${result.stdout}${result.stderr}`);
  const times = fs.readFileSync(report, "utf8");
  const reads = /Haxe module list \((\d+) calls\)/.exec(times);
  assert.ok(reads, `${label} must report the number of module list reads`);
  assert.equal(Number(reads[1]), 1, `${label} must read the post-elimination module list once`);
  // The typed snapshot can include classes eliminated before generation.
  // Count distinct questions from both phases, including negative decisions.
  const unique = /emission decisions \((\d+) distinct keys\)/.exec(times);
  const classes = /class emission decision \((\d+) calls\)/.exec(times);
  const enums = /enum emission decision \((\d+) calls\)/.exec(times);
  assert.ok(unique && classes && enums, label + " must report class and enum decisions\n" + times);
  assert.equal(Number(classes[1]) + Number(enums[1]), Number(unique[1]),
    label + " must decide emission once per key\n" + unique[0] + "\n" + classes[0] + "\n" + enums[0]);
  return outputTree(output);
}

/** Compiles and returns the tree plus the compiler's messages; `extra` adds arguments. */
function compileWithMessages(label, source, output, connect, extra) {
  fs.rmSync(output, { recursive: true, force: true });
  const args = [...connect, "-cp", source, "-lib", "reflaxe.rust", "-D", "rust_no_build", "-D", `rust_output=${output}`, "-main", "Main", ...extra];
  const result = spawnSync(haxe, args, { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${label} failed:\n${result.stdout}${result.stderr}`);
  return { tree: outputTree(output), messages: `${result.stdout}${result.stderr}` };
}

/** The reuse part: see the header. Returns how many units the requests reused. */
function checkReuse(scratch, connect) {
  const source = path.join(scratch, "reuse-src");
  fs.mkdirSync(source);
  const write = (name, text) => fs.writeFileSync(path.join(source, name), text);
  const helper = (value) => `@:rustAllowRaw\nclass Helper {\n\tpublic static function answer():Int {\n\t\tvar x:Int = untyped __rust__("${value}");\n`
    + "\t\treturn x;\n\t}\n}\n";
  const main = (extra) => `@:rustAllowRaw\nclass Main {\n\tstatic function main() {\n\t\tvar y:Int = untyped __rust__("1");\n`
    + `\t\ttrace(Helper.answer() + y${extra});\n`
    + "\t\ttrace(new Aa().get() + new Bb().get() + new Cc().get() + new Dd().get() + new Ss().get());\n\t}\n}\n";
  write("Main.hx", main(""));
  write("Helper.hx", helper("40 + 2"));
  for (const name of ["Aa", "Bb", "Cc", "Dd"]) {
    write(`${name}.hx`, `@:rustAllowRaw\nclass ${name} {\n\tpublic function new() {}\n\n\tpublic function get():Int {\n`
      + `\t\tvar x:Int = untyped __rust__("${name.length}");\n\t\treturn x;\n\t}\n}\n`);
  }
  write("Ss.hx", "@:rustAllowRaw\nclass Ss extends Bb {\n\tpublic function new() {\n\t\tsuper();\n\t}\n\n\toverride public function get():Int {\n"
    + '\t\tvar y:Int = untyped __rust__("7");\n\t\treturn y + super.get();\n\t}\n}\n');
  const logs = ["-D", "reflaxe_rust_effect_ledger_log", "-D", "reflaxe_rust_facts_log", "-D", "reflaxe_rust_profile=metal", "-D", "rust_metal_allow_fallback",
    "-D", "rust_metal_viability_report", "-D", "rust_debug_metal_raw"];
  const reuse = ["-D", "reflaxe_rust_incremental", "-D", "reflaxe_rust_incremental_log"];
  const verdictsOf = (tree) => new Map(tree["incremental_log.txt"].split("\n").filter((line) => line.length > 0).map((line) => line.split("\t")));
  const withoutLog = (tree) => {
    const copy = { ...tree };
    delete copy["incremental_log.txt"];
    const listed = JSON.parse(copy["_GeneratedFiles.json"]);
    listed.filesGenerated = listed.filesGenerated.filter((file) => file !== "incremental_log.txt");
    copy["_GeneratedFiles.json"] = JSON.stringify(listed);
    return copy;
  };
  let reusedTotal = 0;
  const request = (label, expectHelper) => {
    const warm = compileWithMessages(label, source, path.join(scratch, "reuse-out"), connect, [...logs, ...reuse]);
    const cold = compileWithMessages(`${label} (cold)`, source, path.join(scratch, "reuse-cold"), [], logs);
    assert.ok(warm.messages.includes("metal raw expr [Helper]") && warm.messages.includes("metal raw expr [Main]"),
      `${label}: the helper's and the main class's warnings must be shown:\n${warm.messages}`);
    assert.equal(warm.messages, cold.messages, `${label}: the server must show what a cold compile shows`);
    assert.deepEqual(withoutLog(warm.tree), cold.tree, `${label}: the server must write what a cold compile writes`);
    const verdicts = verdictsOf(warm.tree);
    assert.equal(verdicts.get("class:.Helper"), expectHelper, `${label}: verdict of class:.Helper`);
    reusedTotal += [...verdicts.values()].filter((verdict) => verdict === "reused").length;
  };
  request("reuse: first request", "no entry");
  request("reuse: repeated request", "reused");
  write("Main.hx", main(" + 1"));
  request("reuse: edit of Main only", "reused");
  write("Helper.hx", helper("40 + 3"));
  request("reuse: edit of Helper", "re-typed");
  request("reuse: repeated request after the edit", "reused");
  return reusedTotal;
}

/**
	Send-sync findings are saved per class (step 9b). A class whose spawned job captures a borrowed value
	is reused across an edit of `Main`, and its warning must still be shown, as a cold compile shows it.
*/
function checkSendSyncReuse(scratch, connect) {
  const source = path.join(scratch, "send-sync-src");
  fs.mkdirSync(source);
  let clock = Date.now() / 1000;
  const write = (name, text) => {
    const file = path.join(source, name);
    fs.writeFileSync(file, text);
    // The server notices an edit by its modification time, and two quick edits can share one tick.
    clock += 10;
    fs.utimesSync(file, clock, clock);
  };
  const main = (value) => `class Main {\n\tstatic function main():Void {\n\t\tSpawner.run();\n\t\ttrace(${value});\n\t}\n}\n`;
  const spawner = (job) => "import rust.Borrow;\nimport sys.thread.Thread;\n\nclass Spawner {\n\tpublic static function run():Void {\n"
    + "\t\tvar values = [1, 2, 3];\n\t\tBorrow.withRef(values, borrowed -> {\n" + job + "\t\t});\n\t}\n}\n";
  const capturing = "\t\t\tThread.create(() -> {\n\t\t\t\tvar keep = borrowed;\n\t\t\t\tSys.println(Std.string(keep));\n\t\t\t});\n";
  const owned = "\t\t\tThread.create(() -> Sys.println(\"owned\"));\n";
  const reuse = ["-D", "reflaxe_rust_incremental", "-D", "reflaxe_rust_incremental_log"];
  const unit = "send-sync:class:Spawner|Spawner";
  const warnings = (messages) => messages.split("HXRS-SEND-SYNC-WARNING").length - 1;
  const request = (label, expected, warns) => {
    const warm = compileWithMessages(label, source, path.join(scratch, "send-sync-out"), connect, reuse);
    const cold = compileWithMessages(`${label} (cold)`, source, path.join(scratch, "send-sync-cold"), [], []);
    assert.equal(warnings(cold.messages), warns ? 1 : 0, `${label}: send-sync warnings of the cold compile:\n${cold.messages}`);
    assert.equal(warm.messages, cold.messages, `${label}: the server must show what a cold compile shows`);
    const verdicts = new Map(warm.tree["incremental_log.txt"].split("\n").filter((line) => line.length > 0).map((line) => {
      const tab = line.indexOf("\t");
      return [line.slice(0, tab), line.slice(tab + 1)];
    }));
    assert.equal(verdicts.get(unit), expected, `${label}: verdict of ${unit}`);
  };
  write("Main.hx", main("1"));
  write("Spawner.hx", spawner(capturing));
  request("send-sync: first request", "no entry", true);
  write("Main.hx", main("2"));
  request("send-sync: edit of Main only", "reused", true);
  write("Spawner.hx", spawner(owned));
  request("send-sync: the job no longer captures the borrowed value", "re-typed", false);
  request("send-sync: repeated request", "reused", false);
}

/**
	Conversions of type-parameter values to Dynamic put bounds on generic code elsewhere and define the
	`hx_box` module (haxe_rust-foaf). `Shelf.put` shares its bounds with the override in `BoxShelf`, which
	`Shelf` does not depend on, so Haxe does not type `Shelf` again when only the override starts to box:
	the `generic-needs` answer must reject the saved unit. A new type argument in `Main` leaves `Shelf`
	reused, and the module must gain its implementation.
*/
function checkGenericNeedReuse(scratch, connect) {
  const source = path.join(scratch, "generic-need-src");
  fs.mkdirSync(source);
  let clock = Date.now() / 1000;
  const write = (name, text) => {
    const file = path.join(source, name);
    fs.writeFileSync(file, text);
    // The server notices an edit by its modification time, and two quick edits can share one tick.
    clock += 10;
    fs.utimesSync(file, clock, clock);
  };
  const main = (extra) => "class Main {\n\tstatic function main():Void {\n\t\tvar shelf = new Shelf();\n\t\tSys.println(shelf.put(1));\n"
    + `\t\tvar boxes = new BoxShelf();\n\t\tSys.println(boxes.put(2));\n${extra}\t}\n}\n`;
  const boxShelf = (body) => "class BoxShelf extends Shelf {\n\tpublic function new() {\n\t\tsuper();\n\t}\n\n"
    + `\toverride public function put<T>(value:T):Bool {\n${body}\t}\n}\n`;
  const reuse = ["-D", "reflaxe_rust_incremental", "-D", "reflaxe_rust_incremental_log"];
  const unit = "class:.Shelf";
  const request = (label, expected) => {
    const warm = compileWithMessages(label, source, path.join(scratch, "generic-need-out"), connect, reuse);
    const cold = compileWithMessages(`${label} (cold)`, source, path.join(scratch, "generic-need-cold"), [], []);
    const verdicts = new Map(warm.tree["incremental_log.txt"].split("\n").filter((line) => line.length > 0).map((line) => line.split("\t")));
    assert.equal(warm.messages, cold.messages, `${label}: the server must show what a cold compile shows`);
    const generated = (tree) => Object.fromEntries(Object.entries(tree).filter(([file]) => file.startsWith("src/") || file === "rust-source-map.json"));
    assert.deepEqual(generated(warm.tree), generated(cold.tree), `${label}: the server must write what a cold compile writes`);
    if (expected === "stale")
      assert.match(verdicts.get(unit), /generic-needs/, `${label}: ${unit} must be lowered again because of its bounds`);
    else
      assert.equal(verdicts.get(unit), expected, `${label}: verdict of ${unit}`);
    return cold.tree;
  };
  const bounded = /fn put<T: crate::hx_box::HxBox>/;
  write("Shelf.hx", "class Shelf {\n\tpublic function new() {}\n\n\tpublic function put<T>(value:T):Bool {\n\t\treturn true;\n\t}\n}\n");
  write("BoxShelf.hx", boxShelf("\t\treturn false;\n"));
  write("Main.hx", main(""));
  const plain = request("generic needs: first request", "no entry");
  // `Main` calls `put` through a `Shelf`, so the module has the list of classes (see `checkGenericCallReuse`).
  assert.doesNotMatch(plain["src/hx_box.rs"], /HxBox/, "a program that boxes no type parameter has no conversions");
  assert.doesNotMatch(plain["src/shelf.rs"], bounded);
  write("BoxShelf.hx", boxShelf("\t\tvar boxed:Dynamic = value;\n\t\treturn boxed != null;\n"));
  const boxing = request("generic needs: an override starts to box its value", "stale");
  assert.match(boxing["src/shelf.rs"], bounded);
  assert.match(boxing["src/hx_box.rs"], /impl HxBox for i32/);
  write("Main.hx", main('\t\tSys.println(boxes.put("text"));\n'));
  const wider = request("generic needs: a caller passes a new type", "reused");
  assert.match(wider["src/hx_box.rs"], /impl HxBox for hxrt::string::HxString/);
  write("BoxShelf.hx", boxShelf("\t\treturn false;\n"));
  const unboxed = request("generic needs: the override stops boxing", "stale");
  assert.doesNotMatch(unboxed["src/hx_box.rs"], /HxBox/, "the conversions must be removed when nothing needs them");
  write("Main.hx", "class Main {\n\tstatic function main():Void {\n\t\tSys.println(new BoxShelf().put(2));\n\t}\n}\n");
  const direct = request("generic needs: no call through the parent class", "reused");
  assert.equal(direct["src/hx_box.rs"], undefined, "the hx_box module must be removed when nothing needs it");
}

/**
	A call of a generic method through a parent class goes through a list of the program's classes in the
	`hx_box` module (haxe_rust-1adt). A subclass in a new file does not change a caller of the parent
	class, so the caller's saved output is reused, and the list must still gain and lose that subclass.
*/
function checkGenericCallReuse(scratch, connect) {
  const source = path.join(scratch, "generic-call-src");
  fs.mkdirSync(source);
  let clock = Date.now() / 1000;
  const write = (name, text) => {
    const file = path.join(source, name);
    fs.writeFileSync(file, text);
    // The server notices an edit by its modification time, and two quick edits can share one tick.
    clock += 10;
    fs.utimesSync(file, clock, clock);
  };
  const main = (extra) => "class Main {\n\tstatic function main():Void {\n\t\tSys.println(Caller.run(new Leaf()));\n"
    + `${extra}\t}\n}\n`;
  const child = (name, body) => `class ${name} extends Node {\n\tpublic function new() {\n\t\tsuper();\n\t}\n\n`
    + `\toverride public function visit<R>(make:Int->R):R {\n\t\treturn ${body};\n\t}\n}\n`;
  const reuse = ["-D", "reflaxe_rust_incremental", "-D", "reflaxe_rust_incremental_log"];
  const request = (label, expected) => {
    const warm = compileWithMessages(label, source, path.join(scratch, "generic-call-out"), connect, reuse);
    const cold = compileWithMessages(`${label} (cold)`, source, path.join(scratch, "generic-call-cold"), [], []);
    const verdicts = new Map(warm.tree["incremental_log.txt"].split("\n").filter((line) => line.length > 0).map((line) => line.split("\t")));
    assert.equal(warm.messages, cold.messages, `${label}: the server must show what a cold compile shows`);
    const generated = (tree) => Object.fromEntries(Object.entries(tree).filter(([file]) => file.startsWith("src/") || file === "rust-source-map.json"));
    assert.deepEqual(generated(warm.tree), generated(cold.tree), `${label}: the server must write what a cold compile writes`);
    assert.equal(verdicts.get("class:.Caller"), expected, `${label}: verdict of class:.Caller`);
    return cold.tree["src/hx_box.rs"];
  };
  write("Node.hx", "class Node {\n\tpublic function new() {}\n\n\tpublic function visit<R>(make:Int->R):R {\n\t\treturn make(0);\n\t}\n}\n");
  write("Leaf.hx", child("Leaf", "make(1)"));
  write("Caller.hx", "class Caller {\n\tpublic static function run(node:Node):String {\n\t\treturn node.visit(value -> \"n\" + value);\n\t}\n}\n");
  write("Main.hx", main(""));
  const first = request("generic calls: first request", "no entry");
  assert.match(first, /crate::leaf::__HX_TYPE_ID =>/);
  write("Other.hx", child("Other", "make(2)"));
  write("Main.hx", main("\t\tSys.println(Caller.run(new Other()));\n"));
  assert.match(request("generic calls: a new subclass", "reused"), /crate::other::__HX_TYPE_ID =>/, "a new subclass must be in the list");
  write("Main.hx", main(""));
  assert.doesNotMatch(request("generic calls: the subclass is no longer used", "reused"), /crate::other::/, "a removed subclass must leave the list");
}

async function main() {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-compile-server-"));
  const source = path.join(scratch, "src");
  const output = path.join(scratch, "out");
  fs.mkdirSync(source);
  const mainFile = path.join(source, "Main.hx");
  fs.writeFileSync(path.join(source, "Choice.hx"), "enum Choice { Left; Right; }\n");
  fs.writeFileSync(mainFile, 'class Main {\n\tstatic function main() {\n\t\ttrace(Choice.Left);\n\t\tSys.println("there");\n\t}\n}\n');
  // The lix `haxe` shim serves `--wait <port>` itself and only accepts a bare port.
  const port = await freePort();
  const server = spawn(haxe, ["--wait", String(port)], { cwd: root, stdio: "ignore" });
  const stopOnSignal = (signal) => {
    server.kill("SIGTERM");
    fs.rmSync(scratch, { recursive: true, force: true });
    process.exit(signal === "SIGINT" ? 130 : 143);
  };
  process.once("SIGINT", stopOnSignal);
  process.once("SIGTERM", stopOnSignal);
  try {
    await waitForPort(port);
    const connect = ["--connect", String(port)];
    const first = compile("first request", source, output, connect);
    compile("repeated request without edits", source, output, connect);
    const third = compile("third request without edits", source, output, connect);
    assert.deepEqual(third, first, "a repeated request must write the same crate");
    assert.deepEqual(compile("cold compile", source, path.join(scratch, "cold-1"), []), first, "a server request must write what a cold compile writes");

    fs.writeFileSync(mainFile, 'class Main {\n\tstatic function main() {\n\t\ttrace(Choice.Left);\n\t\tvar counts = new haxe.ds.StringMap<Int>();\n'
      + '\t\tcounts.set("a", 1);\n\t\tSys.println(counts.get("a"));\n\t}\n}\n');
    const edited = compile("request after an edit that needs a new framework module", source, output, connect);
    assert.match(edited["src/main.rs"], /\bmod haxe_ds_string_map;/, "the crate root must declare the module the edit started using");
    assert.deepEqual(compile("cold compile after the edit", source, path.join(scratch, "cold-2"), []), edited,
      "after an edit, a server request must write what a cold compile writes");

    // The source map's digest cache through real compiles: the output iterator encodes each file on its
    // own (step 8d-2). After an edit only changed files are hashed, and a repeated request hashes none.
    // This runs before the probe below, whose different class path makes the server share macro state
    // in a way that hides the counter from this hook.
    const realDigests = (label) => {
      const result = spawnSync(haxe, [...connect, "-cp", source, "-cp", "test/compiler", "-lib", "reflaxe.rust", "-D", "rust_no_build",
        "-D", `rust_output=${output}`, "-main", "Main", "--macro", "RustSourceMapContract.printDigestsComputedAfterGenerate()"],
        { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
      assert.ifError(result.error);
      assert.equal(result.status, 0, `${label} failed:\n${result.stdout}${result.stderr}`);
      const match = /digests-computed=(\d+)/.exec(result.stdout);
      assert.ok(match, `${label} must print the digest count; got:\n${result.stdout}`);
      return { count: Number(match[1]), stdout: result.stdout };
    };
    fs.writeFileSync(mainFile, 'class Main {\n\tstatic function main() {\n\t\ttrace("digests");\n\t}\n}\n');
    const afterEdit = realDigests("real digest request after an edit");
    assert.ok(afterEdit.count >= 1, `a request after an edit must hash the changed file; got:\n${afterEdit.stdout}`);
    const repeated = realDigests("repeated real digest request");
    assert.equal(repeated.count, 0, `a repeated real request must reuse every generated file's digest (haxe_rust-8xlv); got:\n${repeated.stdout}`);
    // Haxe runs every macro static initializer again on each server request unless the field is
    // `@:persistent`. The source map's digest cache must survive, or each request hashes every file again.
    const digestProbe = (label) => {
      const result = spawnSync(haxe, [...connect, "-cp", "src", "-cp", "test/compiler",
        "--macro", "RustSourceMapContract.printDigestsComputedForFixedFile()", "--no-output"],
        { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
      assert.ifError(result.error);
      assert.equal(result.status, 0, `${label} failed:\n${result.stdout}${result.stderr}`);
      return result.stdout.trim();
    };
    assert.equal(digestProbe("first digest probe"), "digests-computed=1", "the first request must hash the new file");
    assert.equal(digestProbe("second digest probe"), "digests-computed=0",
      "a later request must reuse the digest of a generated file whose bytes did not change (haxe_rust-8xlv)");

    const reused = checkReuse(scratch, connect);
    checkSendSyncReuse(scratch, connect);
    checkGenericNeedReuse(scratch, connect);
    checkGenericCallReuse(scratch, connect);
    console.log(`[compile-server-rebuild] OK (with incremental reuse: ${reused} units reused over 5 requests, output and messages equal to cold; `
      + "a reused class's send-sync warning still shown; bounds and conversions of boxed type parameters current; "
        + "generic calls through a parent class reach every subclass)");
  } finally {
    server.kill("SIGTERM");
    fs.rmSync(scratch, { recursive: true, force: true });
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
