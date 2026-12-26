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
//   except `src/main.rs` (the crate root) and `src/hx_box.rs`, which are always regenerated, its unit must be in the re-typed
//   list (typed again, or `not tracked` by the hook), or one of the unit's previous read-log answers must
//   be different now. That is the rule step 10's reuse check applies: it asks the old questions again.
//   A row that only appears is not enough, because no old answer changed.
// - Each unit must write its own file, and on the first request every lowered unit must be in the
//   re-typed list (a cold compile types everything; types the hook cannot see are `not tracked`).
// - After each step the server's output must also equal a cold compile of the same sources, apart from
//   the re-typed list and the incremental log.
// - The server requests also run with `-D reflaxe_rust_incremental_check` (step 10a-3): the server keeps
//   each unit's output (`UnitCache`), decides before lowering which entries still hold, and compares each
//   one that held with what it generated again; a difference stops the request. `incremental_log.txt`
//   must show every unit except the main class as `reusable` after a request without edits, no changed
//   file's unit as `reusable`, only re-typed units as `re-typed`, and every unit a step names as not
//   re-typed as `reusable` when its file did not change.
// - After the steps: a request that fails with a type error, then the file's previous text again (the
//   unit must not be reusable, because Haxe typed it again); a display request between two builds (the
//   cache must survive it); a new define set (nothing reusable); `-D reflaxe_rust_incremental_check_tamper`,
//   which changes one cached entry, so the check must stop the request and the next request must find the
//   cache empty (check mode only); and the first define set again, where the second request must reuse
//   units again. In its
//   own define set, an initialization macro types `Early` before the build hook exists, so `Early` has no
//   typing mark and must stay `not tracked`, also after an edit.
// - The whole sequence runs twice, each time with a new server and a new copy of the fixture: with
//   `-D reflaxe_rust_incremental_check` (verdict `reusable`: the entry is compared with a fresh lowering)
//   and with `-D reflaxe_rust_incremental` (step 10a-4, verdict `reused`: the unit is not lowered and its
//   saved text, effects and reads are used). In reuse mode the comparison with a cold compile after every
//   step covers the whole output tree, the read log, the effect ledger and the source map.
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
const incrementalLog = "incremental_log.txt";
const generatedList = "_GeneratedFiles.json";

// The incremental define of each mode, and the log verdict of an entry that holds.
const modes = {
  check: { define: "reflaxe_rust_incremental_check", ok: "reusable" },
  reuse: { define: "reflaxe_rust_incremental", ok: "reused" },
};
let mode = "check";
const crateRoot = "src/main.rs";
// The conversions of the whole program. Like the crate root, every request writes them again, so they cannot be stale.
const alwaysWritten = new Set([crateRoot, "src/hx_box.rs"]);

// Files that change without an explanation today, by step. Each entry is a known gap; fixing one makes this
// test fail until the entry is removed. Three earlier gaps are closed by read-log questions: `shape` (dead-code
// elimination removing a framework std field, risk R2), `struct-kind` (value-struct inference changed by a use
// elsewhere) and `object-target` (a class caught by type, or converted to from a `Dynamic`, elsewhere).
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
    // The candidate set is the same, so the walks of the classes Haxe did not type again hold.
    structs: "held",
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
    // `Main` already reads `label` through a Dynamic; `Util`'s own name joins the saved names of `Main`.
    name: "read a field through a Dynamic in a second module",
    edit: (src) => replaceIn(src, "incr/Util.hx", "return pair.a * Std.int(pair.b) + @:privateAccess box.secret;",
      "var loose:Dynamic = box;\n\t\ttrace(loose.secret);\n\t\treturn pair.a * Std.int(pair.b) + @:privateAccess box.secret;"),
    mustChange: ["src/incr/box_.rs", "src/incr/util.rs"],
    notRetyped: ["class:incr.Box"],
  },
  {
    // A class name looked up at run time needs the type registry in the crate root.
    name: "look up a class name at run time",
    edit: (src) => replaceIn(src, "incr/Util.hx", "var loose:Dynamic = box;", "trace(Type.getClassName(Type.getClass(box)));\n\t\tvar loose:Dynamic = box;"),
    mustChange: ["src/incr/util.rs"],
    notRetyped: ["class:incr.Box"],
  },
  {
    // `Box.secret` stops being visible to the crate: `Util`'s saved keys must not keep it.
    name: "stop reading a private field from another module",
    edit: (src) => replaceIn(src, "incr/Util.hx", "return pair.a * Std.int(pair.b) + @:privateAccess box.secret;", "return pair.a * Std.int(pair.b);"),
    mustChange: ["src/incr/box_.rs", "src/incr/util.rs"],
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
    // Dead-code elimination removed `details` from the std base class; only `shape` shows it.
    rescanned: [["analysis:class:incr.Problem|incr.Problem", "read changed: shape haxe.Exception", "shape"]],
  },
  {
    name: "remove a member whose Rust name another member shares",
    edit: (src) => replaceIn(src, "incr/Main.hx", "\t\ttrace(names.fooBar());\n", ""),
    mustChange: ["src/incr/names.rs", "src/incr/names_user.rs"],
    notRetyped: ["class:incr.Names", "class:incr.NamesUser"],
    // Dead-code elimination removed `fooBar` from a user class that Haxe did not type again.
    rescanned: [["analysis:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"],
      ["borrow:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"],
      ["visible:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"],
      ["dynamic-use:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"]],
  },
  {
    name: "use a member again that dead-code elimination removed",
    edit: (src) => replaceIn(src, "incr/Main.hx", "\t\ttrace(NamesUser.use(names));\n", "\t\ttrace(names.fooBar());\n\t\ttrace(NamesUser.use(names));\n"),
    mustChange: ["src/incr/names.rs"],
    notRetyped: ["class:incr.Names", "class:incr.NamesUser"],
    // The member is back without Haxe typing `Names` again: its body was not checked in the previous
    // request, so the borrow-region result saved then must not hold.
    rescanned: [["analysis:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"],
      ["borrow:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"],
      ["visible:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"],
      ["dynamic-use:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"],
      ["reserved:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"],
      ["structs:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"],
      ["send-sync:class:incr.Names|incr.Names", "read changed: shape incr.Names", "shape"]],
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
    // A new value-struct candidate changes the set every body walk sees, so no saved walk holds. `Lookup`
    // already names `incr.Extent` by a constant, so its walk now rejects `Extent`: a saved walk reused here
    // would keep `Extent` a struct, and the server's output would differ from a cold compile.
    name: "add a value-struct candidate in a new module",
    edit: (src) => {
      write(src, "incr/Extent.hx", "package incr;\n\nclass Extent {\n\tpublic final w:Int;\n\tpublic final h:Int;\n\n"
        + "\tpublic function new(w:Int, h:Int) {\n\t\tthis.w = w;\n\t\tthis.h = h;\n\t}\n}\n");
      replaceIn(src, "incr/Main.hx", "trace(CoordUser.sum(new Coord(3, 4)));", "trace(CoordUser.sum(new Coord(3, 4)));\n\t\ttrace(new Extent(5, 6).w);");
    },
    mustChange: [],
    retyped: ["class:incr.Main"],
    notRetyped: ["class:incr.Coord", "class:incr.CoordUser", "class:incr.Point", "class:incr.Lookup"],
    structs: "read changed: struct-inference-input",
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
    mustChange: [],
    // The catch asks the thrown object, so its Rust does not list the subclasses (haxe_rust-d51p).
    mustNotChange: ["src/incr/catcher.rs"],
    notRetyped: ["class:incr.Catcher", "class:incr.Fault"],
  },
  {
    // The caught class generates the code that recognizes its objects (haxe_rust-d51p).
    name: "catch a class by type in another module",
    edit: (src) => replaceIn(src, "incr/Main.hx", "trace(Catcher.run());", "trace(Catcher.run());\n\t\ttry {\n\t\t\tthrow new Crash();\n\t\t} catch (thrown:Crash) {\n\t\t\ttrace(1);\n\t\t}"),
    mustChange: ["src/incr/crash.rs"],
    notRetyped: ["class:incr.Crash"],
  },
  {
    name: "compare in an override of a generic method",
    edit: (src) => replaceIn(src, "incr/StrictMatcher.hx", "override public function same<U>(first:U, second:U):Bool {\n\t\treturn true;",
      "override public function same<U>(first:U, second:U):Bool {\n\t\treturn first == second;"),
    mustChange: ["src/incr/matcher.rs"],
    notRetyped: ["class:incr.Matcher"],
  },
  {
    // The bounds Matcher's trait takes from the override stay the same, but lowering Matcher scans the
    // override's body, which now converts `String`. Those conversions belong to StrictMatcher's unit, so
    // a reused Matcher must still log what a cold compile logs (Fable review of step 10a-4).
    name: "mention a new type in an override without changing its bounds",
    edit: (src) => replaceIn(src, "incr/StrictMatcher.hx", "\t\treturn first == second;", "\t\treturn first == second && Std.string(first) != \"\";"),
    mustChange: ["src/incr/strict_matcher.rs"],
    notRetyped: ["class:incr.Matcher"],
  },
  {
    name: "store a value struct in a Dynamic",
    edit: (src) => replaceIn(src, "incr/Main.hx", "trace(Holder.sum(new Point(1, 2)));",
      "trace(Holder.sum(new Point(1, 2)));\n\t\tvar loosePoint:Dynamic = new Point(3, 4);\n\t\ttrace(loosePoint != null);"),
    mustChange: ["src/incr/point.rs", "src/incr/holder.rs"],
    notRetyped: ["class:incr.Point", "class:incr.Holder"],
    rescanned: [["analysis:class:incr.Point|incr.Point", "read changed: struct-kind incr.Point", "struct-kind"],
      ["analysis:class:incr.Holder|incr.Holder", "read changed: struct-kind incr.Point", "struct-kind"]],
  },
  {
    // The new class's unit key is the old one's (`class:.Renamed`), but Haxe typed a different class.
    name: "replace a class by one that takes its path with @:native",
    edit: (src) => {
      fs.rmSync(path.join(src, "Renamed.hx"));
      write(src, "incr/other/Replacement.hx", "package incr.other;\n\n@:native(\"Renamed\")\nclass Replacement {\n\tpublic function new() {}\n\n"
        + "\tpublic function value():Int {\n\t\treturn 2;\n\t}\n}\n");
      replaceIn(src, "incr/Main.hx", "trace(new Renamed().value());", "trace(new incr.other.Replacement().value());");
    },
    mustChange: ["src/renamed.rs"],
  },
  {
    name: "add the replaced class back with another body",
    edit: (src) => {
      write(src, "Renamed.hx", "class Renamed {\n\tpublic function new() {}\n\n\tpublic function value():Int {\n\t\treturn 3;\n\t}\n}\n");
      replaceIn(src, "incr/Main.hx", "trace(new incr.other.Replacement().value());", "trace(new Renamed().value());");
    },
    mustChange: ["src/renamed.rs"],
  },
  // `Queue` stores its private array directly (haxe_rust-bx11). Each step gives other code a way to reach the
  // array, so `Queue` must store a shared array again although Haxe does not type it again.
  {
    name: "share a private array with another module",
    edit: (src) => replaceIn(src, "incr/Main.hx", "trace(new Queue().add(4));",
      "trace(new Queue().add(4));\n\t\ttrace((@:privateAccess new Queue().waiting).length);"),
    mustChange: ["src/incr/queue.rs"],
    notRetyped: ["class:incr.Queue"],
  },
  {
    name: "read a private array by name",
    edit: (src) => replaceIn(src, "incr/Main.hx", "trace((@:privateAccess new Queue().waiting).length);",
      "var looseQueue:Dynamic = new Queue();\n\t\ttrace(looseQueue.waiting);"),
    mustChange: ["src/incr/queue.rs"],
    notRetyped: ["class:incr.Queue"],
  },
  {
    name: "store a private array directly again",
    edit: (src) => replaceIn(src, "incr/Main.hx", "var looseQueue:Dynamic = new Queue();\n\t\ttrace(looseQueue.waiting);", ""),
    mustChange: ["src/incr/queue.rs"],
    notRetyped: ["class:incr.Queue"],
  },
  {
    name: "add a subclass of a class with a private array",
    edit: (src) => {
      write(src, "incr/LongQueue.hx", "package incr;\n\nclass LongQueue extends Queue {\n\tpublic function size():Int {\n\t\treturn waiting.length;\n\t}\n}\n");
      replaceIn(src, "incr/Main.hx", "trace(new Queue().add(4));", "trace(new Queue().add(4));\n\t\ttrace(new LongQueue().size());");
    },
    mustChange: ["src/incr/queue.rs"],
    notRetyped: ["class:incr.Queue"],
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

/**
 * Compiles the copy and returns the output tree. Server requests also run the incremental check.
 * `options.extra` adds arguments, `options.beforeLib` adds them first, ahead of `-lib reflaxe.rust` (where
 * an initialization macro runs before the compiler's own); with `options.fails` the compile must fail and its
 * messages are returned.
 */
function compile(label, src, output, connect, options = {}) {
  fs.rmSync(output, { recursive: true, force: true });
  const args = [...connect, ...(options.beforeLib || []), "-cp", src, "-lib", "reflaxe.rust", "-main", "incr.Main", "-D", "rust_no_build",
    "-D", "rust_nested_modules", "-D", `rust_output=${output}`, "-D", "reflaxe_rust_facts_log", "-D", "reflaxe_rust_retyped_log"];
  if (connect.length > 0) args.push("-D", modes[mode].define, "-D", "reflaxe_rust_incremental_log");
  args.push(...(options.extra || []));
  const result = spawnSync(haxe, args, { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
  assert.ifError(result.error);
  if (options.fails) {
    assert.notEqual(result.status, 0, `${label} should fail`);
    return `${result.stdout}${result.stderr}`;
  }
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
    if (!file.startsWith("src/") || alwaysWritten.has(file)) continue;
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
  delete copy[incrementalLog];
  // Only the server requests write the incremental log, so drop it from the list of generated files too.
  const listed = JSON.parse(copy[generatedList]);
  listed.filesGenerated = listed.filesGenerated.filter((file) => file !== incrementalLog);
  copy[generatedList] = JSON.stringify(listed);
  return copy;
}

/** `incremental_log.txt` as unit -> verdict, for every line, analysis summaries (`analysis:`) included. */
function allVerdicts(tree) {
  assert.ok(tree[incrementalLog] !== undefined, `${incrementalLog} must be written`);
  return new Map(tree[incrementalLog].split("\n").filter((line) => line.length > 0).map((line) => {
    const tab = line.indexOf("\t");
    return [line.slice(0, tab), line.slice(tab + 1)];
  }));
}

const analysisPrefix = "analysis:";
// Start-up passes whose per-unit results are saved between requests (`StartupCache`, steps 9b and 9c).
const startupPrefixes = [analysisPrefix, "borrow:", "visible:", "dynamic-use:", "after-typing:", "reserved:", "structs:", "send-sync:"];
// The value-struct body walks (step 9b-3). A step that changes the candidate set rescans all of them, so
// they are not in `heldPasses`; the steps say what they expect (`structs`).
const structsPrefix = "structs:";
// The start-up passes split by class in step 9b: the borrow-region check, crate-visible field keys, the
// Dynamic field-name scan, the after-typing capture, the reserved-metadata check and the send-sync check.
// Every step must reuse some borrow, crate-visible, after-typing, reserved-metadata and send-sync results.
const heldPasses = ["borrow:", "visible:", "after-typing:", "reserved:", "send-sync:"];
const isStartupUnit = (unit) => startupPrefixes.some((prefix) => unit.startsWith(prefix));

/** The lowered units' verdicts (`UnitCache`). */
function incrementalVerdicts(tree) {
  return new Map([...allVerdicts(tree)].filter(([unit]) => !isStartupUnit(unit)));
}

/** Every start-up pass's saved results' verdicts, analysis included. */
function startupVerdicts(tree) {
  return new Map([...allVerdicts(tree)].filter(([unit]) => isStartupUnit(unit)));
}

/** The saved representation analysis summaries' verdicts (`AnalysisCache`), by `analysis:<kind>:<module>|<path>`. */
function analysisVerdicts(tree) {
  return new Map([...allVerdicts(tree)].filter(([unit]) => unit.startsWith(analysisPrefix)));
}

/** `analysis:class:incr.Shape|incr.Shape` (or `borrow:...`) -> `class:incr.Shape`, the lowered unit of the same declaration. */
function loweredUnitOf(startupUnit) {
  const rest = startupUnit.slice(startupUnit.indexOf(":") + 1);
  const kind = rest.slice(0, rest.indexOf(":"));
  const declaration = rest.slice(rest.indexOf("|") + 1);
  return `${kind}:${declaration.includes(".") ? declaration : `.${declaration}`}`;
}

function assertNoneReusable(tree, label) {
  const reusable = [...allVerdicts(tree)].filter(([, verdict]) => verdict === modes[mode].ok).map(([unit]) => unit);
  assert.deepEqual(reusable, [], `${label}: no cached entry or analysis summary may be reusable`);
}

/** Verdicts that mean the unit can never be cached. */
const neverCached = new Set(["main", "shared file", "not tracked"]);

function assertAllReusable(tree, label) {
  for (const [unit, verdict] of allVerdicts(tree)) {
    if (!neverCached.has(verdict)) assert.equal(verdict, modes[mode].ok, `${label}: ${unit}'s entry must hold`);
  }
  assert.ok([...analysisVerdicts(tree).values()].includes(modes[mode].ok), `${label}: no analysis summary held`);
}

function checkVerdicts(label, before, after, changed, retyped, notRetyped = [], rescanned = []) {
  const verdicts = incrementalVerdicts(after);
  const fileUnit = readLog(after).fileUnit;
  for (const file of changed) {
    const unit = fileUnit.get(file);
    assert.notEqual(verdicts.get(unit), modes[mode].ok, `${label}: ${file} changed, so ${unit}'s cached entry must not hold`);
  }
  for (const [unit, verdict] of verdicts) {
    if (verdict === "re-typed") assert.ok(retyped.has(unit), `${label}: ${unit} is logged as re-typed but Haxe did not type it again`);
  }
  const changedUnits = new Set(changed.map((file) => fileUnit.get(file)));
  for (const unit of notRetyped) {
    if (!changedUnits.has(unit)) assert.equal(verdicts.get(unit), modes[mode].ok, `${label}: ${unit} was not typed again and its file did not change`);
  }
  const reusable = [...verdicts.values()].filter((verdict) => verdict === modes[mode].ok).length;
  assert.ok(reusable > 0, `${label}: no entry held, so the step tested no cached unit`);
  // Analysis summaries (step 9c): `re-typed` only when Haxe typed the declaration again, and a step's
  // `rescanned` units must not hold, for the reason given (the start of the verdict).
  const analysis = analysisVerdicts(after);
  const startup = startupVerdicts(after);
  for (const [unit, verdict] of startup) {
    if (verdict === "re-typed") {
      assert.ok(retyped.has(loweredUnitOf(unit)), `${label}: ${unit} is logged as re-typed but Haxe did not type ${loweredUnitOf(unit)} again`);
    }
  }
  const otherRows = (tree, unit, query) => (readLog(tree).rows.get(unit) || []).filter((line) => line.split("\t")[1] !== query);
  for (const [unit, reason, onlyQuery] of rescanned) {
    assert.ok(startup.has(unit), `${label}: ${unit} has no verdict; units: ${[...startup.keys()].join(", ")}`);
    assert.ok(startup.get(unit).startsWith(reason), `${label}: ${unit}'s saved result must not hold because \`${reason}...\`, `
      + `but its verdict is \`${startup.get(unit)}\``);
    // Without that question the summary would have been reused: the scan's other reads did not change.
    assert.deepEqual(otherRows(after, unit, onlyQuery), otherRows(before, unit, onlyQuery),
      `${label}: only \`${onlyQuery}\` may explain why ${unit} was scanned again`);
  }
  const analysisReusable = [...analysis.values()].filter((verdict) => verdict === modes[mode].ok).length;
  assert.ok(analysisReusable > 0, `${label}: no analysis summary held, so the step tested no saved summary`);
  const passCounts = [];
  for (const prefix of startupPrefixes.slice(1)) {
    const pass = [...startup].filter(([unit]) => unit.startsWith(prefix));
    const held = pass.filter(([, verdict]) => verdict === modes[mode].ok).length;
    if (heldPasses.includes(prefix)) assert.ok(held > 0, `${label}: no ${prefix} result held, so the step tested no saved result`);
    passCounts.push(`${held}/${pass.length} ${prefix.slice(0, -1)}`);
  }
  return `${reusable} ${modes[mode].ok}, ${analysisReusable}/${analysis.size} summaries, ${passCounts.join(", ")}`;
}

/**
	The value-struct body walks (step 9b-3): they record no `struct-kind` or `struct-mutating` rows, which
	would describe the candidate set rather than the final one. `expected` is `held` (some walk holds) or
	the start of the verdict every walk Haxe did not type again must have.
*/
function checkStructsUnits(label, tree, retyped, expected) {
  const verdicts = [...startupVerdicts(tree)].filter(([unit]) => unit.startsWith(structsPrefix));
  assert.ok(verdicts.length > 0, `${label}: no value-struct body walk has a verdict`);
  for (const [unit, lines] of readLog(tree).rows) {
    if (!unit.startsWith(structsPrefix)) continue;
    const kindRows = lines.filter((line) => ["struct-kind", "struct-mutating"].includes(line.split("\t")[1]));
    assert.deepEqual(kindRows, [], `${label}: ${unit} must not record struct-kind or struct-mutating rows`);
  }
  if (expected === "held") {
    assert.ok(verdicts.some(([, verdict]) => verdict === modes[mode].ok), `${label}: no value-struct body walk held`);
  } else if (expected !== undefined) {
    for (const [unit, verdict] of verdicts) {
      if (verdict === "re-typed" || verdict === "no entry" || neverCached.has(verdict)) continue;
      assert.ok(verdict.startsWith(expected), `${label}: ${unit}'s walk must not hold because \`${expected}...\`, but its verdict is \`${verdict}\``);
    }
  }
}

/** One server and one copy of the fixture, through every step, in the current `mode`. */
async function runMode() {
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
    assert.deepEqual([...allVerdicts(previous).values()].filter((verdict) => verdict !== "no entry" && !neverCached.has(verdict)), [],
      "on the first request no unit has a cached entry");
    const repeat = compile("repeated request without edits", src, warmOut, connect);
    assert.deepEqual([...typedUnits(repeat)], [], "a request without edits types nothing again");
    assert.deepEqual(unexplained(previous, repeat).changed, [], "a request without edits changes no file");
    assertAllReusable(repeat, "after a request without edits");
    previous = repeat;

    const report = [];
    for (const step of steps) {
      step.edit(src);
      const current = compile(step.name, src, warmOut, connect);
      const { changed, missing } = unexplained(previous, current);
      for (const file of step.mustNotChange ?? [])
        assert.ok(!changed.includes(file), `${step.name}: ${file} should not change; changed: ${changed.join(", ")}`);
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
      const reusable = checkVerdicts(step.name, previous, current, changed, retyped, step.notRetyped, step.rescanned);
      checkStructsUnits(step.name, current, retyped, step.structs);
      const cold = compile(`${step.name} (cold)`, src, path.join(scratch, "cold"), []);
      assert.deepEqual(withoutRetypedLog(current), withoutRetypedLog(cold), `${step.name}: the server must write what a cold compile writes`);
      report.push(`${step.name}: ${changed.length} changed, ${reusable}`);
      previous = current;
    }

    // Rule 1: the failed request types Util and so removes its entry. With its previous text back, Haxe
    // may or may not type Util again, but its entry is gone either way, so it must be lowered again.
    const utilFile = path.join(src, "incr/Util.hx");
    const utilText = fs.readFileSync(utilFile, "utf8");
    replaceIn(src, "incr/Util.hx", "var pair:Pair = {a: 1, b: 2};", "var pair:Pair = {a: 1, b: 2};\n\t\tvar broken:Int = \"text\";");
    const typeError = compile("a type error", src, warmOut, connect, { fails: true });
    assert.match(typeError, /String should be Int/, `the type error must be reported:\n${typeError}`);
    fs.writeFileSync(utilFile, utilText);
    const restored = compile("the previous text after a failed request", src, warmOut, connect);
    assert.notEqual(incrementalVerdicts(restored).get("class:incr.Util"), modes[mode].ok,
      "Haxe typed Util again in the failed request, so its entry must not hold");
    const restoredReusable = checkVerdicts("the previous text after a failed request", previous, restored, [], retypedUnits(restored));
    assert.deepEqual(withoutRetypedLog(restored), withoutRetypedLog(compile("the previous text (cold)", src, path.join(scratch, "cold"), [])),
      "after a failed request, the server must write what a cold compile writes");
    report.push(`failed request, then the previous text: ${restoredReusable}`);

    // An editor's display request types files but writes nothing; the next build must still reuse.
    compile("the build before a display request", src, warmOut, connect);
    const display = spawnSync(haxe, ["--connect", String(port), "-cp", src, "-lib", "reflaxe.rust", "-main", "incr.Main", "-D", "rust_no_build",
      "-D", "rust_nested_modules", "-D", `rust_output=${warmOut}`, "-D", "reflaxe_rust_facts_log", "-D", "reflaxe_rust_retyped_log",
      "-D", modes[mode].define, "-D", "reflaxe_rust_incremental_log", "--display", `${path.join(src, "incr/Main.hx")}@0@diagnostics`],
      { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
    assert.ifError(display.error);
    assert.equal(display.status, 0, `the display request failed:\n${display.stdout}${display.stderr}`);
    assertAllReusable(compile("the build after a display request", src, warmOut, connect), "after a display request");

    // An initialization macro ahead of `-lib reflaxe.rust` types `Early` before the build hook exists, so
    // `Early` never carries a typing mark: it must stay `not tracked` on a repeated request and after an
    // edit. It runs under its own define set, with the macro from that set's first request: the compiler's
    // initialization macro adds a define, so Haxe refuses to mix an early-typed module with a copy it
    // cached in a request without the macro.
    const early = { beforeLib: ["--macro", "EarlyTyper.run()"], extra: ["-D", "incr_early_typing"] };
    const earlyVerdict = (label) => incrementalVerdicts(compile(label, src, warmOut, connect, early)).get("class:incr.Early");
    assert.equal(earlyVerdict("an initialization macro that types Early"), "not tracked", "a class typed before the build hook has no typing mark");
    assert.equal(earlyVerdict("the same request again"), "not tracked", "a class typed before the build hook gets no entry");
    replaceIn(src, "incr/Early.hx", "return 1;", "return 2;");
    assert.equal(earlyVerdict("edit Early, which the initialization macro types"), "not tracked",
      "a class typed before the build hook exists has no typing mark, so the cache must not keep it");

    // A late struct rejection (step 9c): `Coord`'s own scan rejects it while inference still accepts it, so
    // the inference loop runs a second pass. In that pass a unit uses the summary its first pass staged,
    // unless it raised the rejection or read `struct-kind` of `Coord`. The log keeps a reused unit's
    // first-pass verdict and gives the rescanned units' second-pass reasons. Both requests must write what
    // a cold compile with the same defines writes; the second also starts from saved summaries.
    const late = { extra: ["-D", "reflaxe_rust_force_late_struct_rejection=incr.Coord", "-D", "rust_value_struct_inference_report"] };
    const lateCold = withoutRetypedLog(compile("a forced late struct rejection (cold)", src, path.join(scratch, "cold"), [], late));
    assert.match(lateCold["value_struct_inference.txt"], /^rejected\|incr\.Coord\|/m, "the forced late rejection must reject Coord");
    const coordUnit = "analysis:class:incr.Coord|incr.Coord";
    const coordUserUnit = "analysis:class:incr.CoordUser|incr.CoordUser";
    for (const [label, firstPassOk] of [["a forced late struct rejection", false], ["the forced late struct rejection again", true]]) {
      const tree = compile(label, src, warmOut, connect, late);
      assert.deepEqual(withoutRetypedLog(tree), lateCold, `${label}: the server must write what a cold compile writes`);
      const verdicts = analysisVerdicts(tree);
      assert.equal(verdicts.get(coordUnit), "raised a late struct rejection", `${label}: Coord raised the rejection, so its summary must not hold`);
      assert.ok((verdicts.get(coordUserUnit) || "").startsWith("read changed: struct-kind incr.Coord was `copy`, now `0`"),
        `${label}: CoordUser read whether Coord is a struct, so the second pass must scan it again; verdict: ${verdicts.get(coordUserUnit)}`);
      const held = [...verdicts.values()].filter((verdict) => verdict === modes[mode].ok).length;
      if (firstPassOk) assert.ok(held > 0, `${label}: summaries saved by the previous request must hold in the first pass`);
      else assert.equal(held, 0, `${label}: the first request of a define set has no saved summary`);
      report.push(`${label}: ${held}/${verdicts.size} summaries held`);
    }

    // A new define set makes Haxe start a new macro context, which empties the cache. With the same set on
    // the next request, the tamper define changes the first reusable entry; the check must stop that
    // request and empty the cache.
    const tamper = ["-D", "reflaxe_rust_incremental_check_tamper"];
    assertNoneReusable(compile("a new define set", src, warmOut, connect, { extra: tamper }), "a new define set");
    if (mode === "check") {
      const tampered = compile("a changed cache entry", src, warmOut, connect, { extra: tamper, fails: true });
      assert.match(tampered, /incremental check: the cached entry of `[^`]+` differs from what this request generated/,
        `the check must name the changed entry:\n${tampered}`);
      assertNoneReusable(compile("the request after a failed check", src, warmOut, connect, { extra: tamper }), "after a failed check");
    }

    // Back to the first define set: Haxe still has its typed classes, and the cache refills on the first
    // request, so the second one reuses again (haxe_rust-cddt.15).
    assertNoneReusable(compile("the first define set again", src, warmOut, connect), "the first define set again");
    assertAllReusable(compile("the first define set, second request", src, warmOut, connect), "the first define set, second request");

    return `${mode}: ${report.join("; ")}${mode === "check" ? "; a changed entry stops the request" : ""}`;
  } finally {
    server.kill("SIGTERM");
    fs.rmSync(scratch, { recursive: true, force: true });
  }
}

async function main() {
  const reports = [];
  // INCREMENTAL_EXPLAIN_MODES=reuse (or check) runs one mode, for development.
  const only = process.env.INCREMENTAL_EXPLAIN_MODES;
  for (const each of Object.keys(modes).filter((name) => !only || only.split(",").includes(name))) {
    mode = each;
    reports.push(await runMode());
  }
  console.log(`[incremental-explain] OK (${steps.length} edits, each with the check and with reuse; ${reports.join(" | ")})`);
}

main().catch((error) => {
  console.error(error.message);
  process.exit(1);
});
