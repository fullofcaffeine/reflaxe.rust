#!/usr/bin/env node
"use strict";

// Contract (haxe_rust-qpam step 8c): after an edit, every generated file that changes in a compile-server
// rebuild is explained, either because Haxe typed its class or enum again in that request, or because the
// class's read log shows a changed answer to a whole-program question.
//
// Incremental generation will reuse a class's saved Rust when neither holds. A changed file with neither
// explanation would then be stale, so this test lists every such file; the list must equal
// `knownUnexplained`, which names the gaps that later steps close (haxe_rust-cddt.6).
//
// How
// - `test/contract/incremental_explain` is copied to a scratch folder and compiled through a `haxe --wait`
//   server this test starts and stops, with `-D reflaxe_rust_retyped_log` (`retyped_log.txt`: the types
//   Haxe typed in this request) and `-D reflaxe_rust_facts_log` (`facts_read_log.txt`, whose
//   `output-file` rows map a generated file to its unit).
// - Each step edits the copy and requests a rebuild. For every file under `src/` whose bytes changed,
//   except `src/main.rs` (the crate root, which is always regenerated), its unit must be in the re-typed
//   list (typed again, or `not tracked` by the hook), or one of the unit's previous read-log answers must
//   be different now. That is the rule step 10's reuse check applies: it asks the old questions again.
//   A row that only appears is not enough, because no old answer changed.
// - Each unit must write its own file, and on the first request every lowered unit must be in the
//   re-typed list (a cold compile types everything; types the hook cannot see are `not tracked`).
// - After each step the server's output must also equal a cold compile of the same sources, apart from
//   the re-typed list.
//
// What it does not cover:
// - Added and removed files. Incremental generation takes the list of units from Haxe in each request, so
//   a new unit is lowered and a missing one is not written.
// - Files outside `src/` (`rust-source-map.json`, `_GeneratedFiles.json`, reports) change on most edits;
//   only the warm-equals-cold check covers them until the effect ledger (step 8d).

const assert = require("node:assert/strict");
const fs = require("node:fs");
const net = require("node:net");
const os = require("node:os");
const path = require("node:path");
const { spawn, spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const fixture = path.join(root, "test", "contract", "incremental_explain");
const compileTimeoutMs = 300_000;
const factsLog = "facts_read_log.txt";
const retypedLog = "retyped_log.txt";
const crateRoot = "src/main.rs";

// Files that change without an explanation today, by step. Each entry is a known gap; fixing one makes this
// test fail until the entry is removed. Three earlier gaps are closed by read-log questions: `shape` (dead-code
// elimination removing a framework std field, risk R2), `struct-kind` (value-struct inference changed by a use
// elsewhere) and `catch-subtypes` (a new subclass of a class caught by type).
const knownUnexplained = {};

// Each step names files that must change (or the step tests nothing) and units that must not be typed again
// (so their change is explained by the read log, not by re-typing; this also fails if the re-typed list ever
// names every unit, which would explain everything).
const steps = [
  {
    name: "body edit",
    edit: (src) => replaceIn(src, "incr/Util.hx", "return pair.a + Std.int(pair.b);", "return pair.a * Std.int(pair.b);"),
    mustChange: ["src/incr/util.rs"],
    retyped: ["class:incr.Util", "class:incr.Main"],
    notRetyped: ["class:incr.Box", "class:incr.Shape", "class:incr.Tree", "enum:incr.Mode"],
  },
  {
    name: "add a subclass in another module",
    edit: (src) => {
      write(src, "incr/Circle.hx", "package incr;\n\nclass Circle extends Shape {\n\tpublic function new() {\n\t\tsuper();\n\t}\n\n"
        + "\toverride public function area():Float {\n\t\treturn 3.0;\n\t}\n}\n");
      replaceIn(src, "incr/Main.hx", "[new Shape()]", "[new Shape(), new Circle()]");
    },
    mustChange: ["src/incr/shape.rs"],
    notRetyped: ["class:incr.Shape"],
  },
  {
    name: "read a private field from another module",
    edit: (src) => replaceIn(src, "incr/Util.hx", "return pair.a * Std.int(pair.b);", "return pair.a * Std.int(pair.b) + @:privateAccess box.secret;"),
    mustChange: ["src/incr/box_.rs"],
    notRetyped: ["class:incr.Box"],
  },
  {
    name: "read a field through a Dynamic",
    edit: (src) => replaceIn(src, "incr/Main.hx", "trace(box.label);", "trace(box.label);\n\t\tvar loose:Dynamic = box;\n\t\ttrace(loose.label);"),
    mustChange: ["src/incr/box_.rs"],
    notRetyped: ["class:incr.Box"],
  },
  {
    name: "add a class in a nested package",
    edit: (src) => {
      write(src, "incr/tree/Leaf.hx", "package incr.tree;\n\nclass Leaf {\n\tpublic static function depth():Int {\n\t\treturn 2;\n\t}\n}\n");
      replaceIn(src, "incr/Main.hx", "trace(Tree.size());", "trace(Tree.size());\n\t\ttrace(incr.tree.Leaf.depth());");
    },
    mustChange: ["src/incr/tree.rs"],
    notRetyped: ["class:incr.Tree"],
  },
  {
    name: "remove the last use of a framework std method",
    edit: (src) => replaceIn(src, "incr/Main.hx", "\t\ttrace(counts.exists(\"a\"));\n", ""),
    mustChange: ["src/haxe/ds/string_map.rs"],
    notRetyped: ["class:haxe.ds.StringMap"],
  },
  {
    name: "remove the last use of a std base-class method",
    edit: (src) => replaceIn(src, "incr/Main.hx", "\t\ttrace(problem.details());\n", "\t\ttrace(problem.message);\n"),
    mustChange: ["src/incr/problem.rs"],
    notRetyped: ["class:incr.Problem"],
  },
  {
    name: "remove a member whose Rust name another member shares",
    edit: (src) => replaceIn(src, "incr/Main.hx", "\t\ttrace(names.fooBar());\n", ""),
    mustChange: ["src/incr/names.rs", "src/incr/names_user.rs"],
    notRetyped: ["class:incr.Names", "class:incr.NamesUser"],
  },
  {
    name: "edit a typedef",
    edit: (src) => replaceIn(src, "incr/Pair.hx", "\tb:Int\n", "\tb:Float\n"),
    mustChange: ["src/incr/util.rs"],
    retyped: ["class:incr.Util"],
  },
  {
    name: "edit an enum",
    edit: (src) => replaceIn(src, "incr/Mode.hx", "\tFast;\n", "\tFast;\n\tCareful;\n"),
    mustChange: ["src/incr/mode.rs"],
    retyped: ["enum:incr.Mode"],
  },
  {
    name: "edit an abstract's method body",
    edit: (src) => replaceIn(src, "incr/Meters.hx", "return this * 2;", "return this * 3;"),
    mustChange: ["src/incr/_meters/meters_impl_.rs"],
    retyped: ["class:incr._Meters.Meters_Impl_"],
  },
  {
    name: "edit a @:generic class body",
    edit: (src) => replaceIn(src, "incr/Gen.hx", "return value;", "var held = value;\n\t\treturn held;"),
    mustChange: ["src/incr/gen_int.rs"],
    retyped: ["class:incr.Gen", "class:incr.Gen_Int"],
  },
  {
    name: "remove a subclass",
    edit: (src) => replaceIn(src, "incr/Main.hx", "[new Shape(), new Circle()]", "[new Shape()]"),
    mustChange: ["src/incr/shape.rs"],
    notRetyped: ["class:incr.Shape"],
  },
  {
    name: "add a subclass of a caught class",
    edit: (src) => {
      write(src, "incr/Glitch.hx", "package incr;\n\nclass Glitch extends Fault {}\n");
      replaceIn(src, "incr/Main.hx", "trace(Catcher.run());", "trace(Catcher.run());\n\t\ttrace(new Glitch());");
    },
    mustChange: ["src/incr/catcher.rs"],
    notRetyped: ["class:incr.Catcher", "class:incr.Fault"],
  },
  {
    name: "compare in an override of a generic method",
    edit: (src) => replaceIn(src, "incr/StrictMatcher.hx", "override public function same<U>(first:U, second:U):Bool {\n\t\treturn true;",
      "override public function same<U>(first:U, second:U):Bool {\n\t\treturn first == second;"),
    mustChange: ["src/incr/matcher.rs"],
    notRetyped: ["class:incr.Matcher"],
  },
  {
    name: "store a value struct in a Dynamic",
    edit: (src) => replaceIn(src, "incr/Main.hx", "trace(Holder.sum(new Point(1, 2)));",
      "trace(Holder.sum(new Point(1, 2)));\n\t\tvar loosePoint:Dynamic = new Point(3, 4);\n\t\ttrace(loosePoint != null);"),
    mustChange: ["src/incr/point.rs", "src/incr/holder.rs"],
    notRetyped: ["class:incr.Point", "class:incr.Holder"],
  },
];

let editClock = Math.floor(Date.now() / 1000);

/** Writes a source file and moves its modification time forward, so the server sees the change. */
function write(src, relative, text) {
  const file = path.join(src, relative);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, text);
  editClock += 10;
  fs.utimesSync(file, editClock, editClock);
}

function replaceIn(src, relative, before, after) {
  const text = fs.readFileSync(path.join(src, relative), "utf8");
  assert.ok(text.includes(before), `${relative} must contain ${JSON.stringify(before)}`);
  write(src, relative, text.replace(before, after));
}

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
      const relative = path.relative(dir, full).split(path.sep).join("/");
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

function compile(label, src, output, connect) {
  fs.rmSync(output, { recursive: true, force: true });
  const args = [...connect, "-cp", src, "-lib", "reflaxe.rust", "-main", "incr.Main", "-D", "rust_no_build",
    "-D", "rust_nested_modules", "-D", `rust_output=${output}`, "-D", "reflaxe_rust_facts_log", "-D", "reflaxe_rust_retyped_log"];
  const result = spawnSync(haxe, args, { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${label} failed:\n${result.stdout}${result.stderr}`);
  return outputTree(output);
}

/** Read-log rows grouped by unit, and the unit that writes each file. */
function readLog(tree) {
  assert.ok(tree[factsLog] !== undefined, `${factsLog} must be written`);
  const rows = new Map();
  const fileUnit = new Map();
  for (const line of tree[factsLog].split("\n")) {
    if (line.length === 0) continue;
    const [unit, query, , answer] = line.split("\t");
    if (!rows.has(unit)) rows.set(unit, []);
    rows.get(unit).push(line);
    if (query === "output-file") {
      assert.ok(!fileUnit.has(answer) || fileUnit.get(answer) === unit,
        `${fileUnit.get(answer)} and ${unit} both write ${answer}; a changed file must belong to one unit`);
      fileUnit.set(answer, unit);
    }
  }
  return { rows, fileUnit };
}

/** Every logged answer by `question<TAB>key`. Answers agree across units (FactReadLog checks that). */
function answersByQuestion(log) {
  const answers = new Map();
  for (const lines of log.rows.values()) {
    for (const line of lines) {
      const [, query, key, answer] = line.split("\t");
      if (query !== "output-file") answers.set(`${query}\t${key}`, answer);
    }
  }
  return answers;
}

/** True when one of the unit's previous answers is different now (an answer no longer asked does not count). */
function oldAnswerChanged(unit, was, nowAnswers) {
  for (const line of was.rows.get(unit) || []) {
    const [, query, key, answer] = line.split("\t");
    if (query === "output-file") continue;
    const now = nowAnswers.get(`${query}\t${key}`);
    if (now !== undefined && now !== answer) return true;
  }
  return false;
}

/** Units in `retyped_log.txt`: typed in this request, or `not tracked` (to be treated as typed again). */
function retypedUnits(tree) {
  assert.ok(tree[retypedLog] !== undefined, `${retypedLog} must be written`);
  return new Set(tree[retypedLog].split("\n").filter((line) => line.length > 0).map((line) => line.split("\t")[0]));
}

/** Units the hook saw being typed in this request (without the `not tracked` ones). */
function typedUnits(tree) {
  return new Set(tree[retypedLog].split("\n").filter((line) => line.length > 0 && !line.includes("\t")));
}

/** Changed `src/` files (not the crate root) that are neither re-typed nor shown by a changed log. */
function unexplained(before, after) {
  const was = readLog(before);
  const now = readLog(after);
  const nowAnswers = answersByQuestion(now);
  const retyped = retypedUnits(after);
  const changed = [];
  const missing = [];
  for (const file of Object.keys(after).sort()) {
    if (!file.startsWith("src/") || file === crateRoot) continue;
    if (before[file] === undefined || before[file] === after[file]) continue;
    changed.push(file);
    const unit = now.fileUnit.get(file);
    if (unit === undefined) {
      missing.push(`${file} (no unit writes it)`);
      continue;
    }
    if (retyped.has(unit)) continue;
    if (!oldAnswerChanged(unit, was, nowAnswers)) missing.push(file);
  }
  return { changed, missing };
}

function withoutRetypedLog(tree) {
  const copy = { ...tree };
  delete copy[retypedLog];
  return copy;
}

async function main() {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-incremental-explain-"));
  const src = path.join(scratch, "src");
  fs.cpSync(fixture, src, { recursive: true });
  const port = await freePort();
  // The lix `haxe` shim serves `--wait <port>` itself and only accepts a bare port.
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
    const warmOut = path.join(scratch, "warm");
    let previous = compile("first request", src, warmOut, connect);
    const firstListed = retypedUnits(previous);
    const unlisted = [...readLog(previous).fileUnit.values()].filter((unit) => !firstListed.has(unit));
    assert.deepEqual(unlisted, [], "on the first request every lowered unit must be typed or listed as not tracked");
    for (const unit of ["class:incr.Gen_Int", "class:haxe.Exception"]) {
      assert.ok(firstListed.has(unit) && !typedUnits(previous).has(unit), `${unit} is invisible to the build hook and must be listed as not tracked`);
    }
    const repeat = compile("repeated request without edits", src, warmOut, connect);
    assert.deepEqual([...typedUnits(repeat)], [], "a request without edits types nothing again");
    assert.deepEqual(unexplained(previous, repeat).changed, [], "a request without edits changes no file");
    previous = repeat;

    const report = [];
    for (const step of steps) {
      step.edit(src);
      const current = compile(step.name, src, warmOut, connect);
      const { changed, missing } = unexplained(previous, current);
      for (const file of step.mustChange) {
        assert.ok(changed.includes(file), `${step.name}: ${file} should change, or the step no longer tests anything; changed: ${changed.join(", ")}`);
      }
      const retyped = retypedUnits(current);
      for (const unit of step.retyped || []) assert.ok(retyped.has(unit), `${step.name}: Haxe should type ${unit} again; re-typed: ${[...retyped].join(", ")}`);
      for (const unit of step.notRetyped || []) assert.ok(!retyped.has(unit), `${step.name}: ${unit} should not be typed again; re-typed: ${[...retyped].join(", ")}`);
      assert.deepEqual(missing, knownUnexplained[step.name] || [], `${step.name}: these files changed although their `
        + "unit was not typed again and its read log shows no changed answer, so incremental generation would keep stale "
        + "Rust for them. Record the whole-program question their Rust depends on (FactReadLog), or, for a known gap, "
        + `list them in knownUnexplained. Re-typed: ${[...retypedUnits(current)].join(", ")}`);
      const cold = compile(`${step.name} (cold)`, src, path.join(scratch, "cold"), []);
      assert.deepEqual(withoutRetypedLog(current), withoutRetypedLog(cold), `${step.name}: the server must write what a cold compile writes`);
      report.push(`${step.name}: ${changed.length} changed`);
      previous = current;
    }
    console.log(`[incremental-explain] OK (${steps.length} edits; ${report.join("; ")})`);
  } finally {
    server.kill("SIGTERM");
    fs.rmSync(scratch, { recursive: true, force: true });
  }
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
