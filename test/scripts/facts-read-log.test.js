#!/usr/bin/env node
"use strict";

// Contract: `-D reflaxe_rust_facts_log` writes `facts_read_log.txt`, which lists for each lowered class and
// enum the questions about the rest of the program its Rust depended on (haxe_rust-qpam step 8a).
//
// 1. `FactReadLogContract` checks the recorder's rules directly: one entry per unit and question,
//    questions outside a unit dropped, memo frames (reads saved with a cached value and replayed on a
//    hit, nested and left-open frames, refused hits in recompute mode), nothing recorded when off, and
//    an internal compiler error when a question gets a different answer, in another unit or the same
//    one, when a unit starts inside an open frame, or when a frame is closed twice.
// 2. Recording is passive: the fixture below and the larger `sys_db_mysql_compile` snapshot are compiled
//    with and without the define, and every generated file except the log must be byte-identical.
// 3. `test/contract/facts_read_log` is compiled once in full and once per variant define. Each variant
//    removes uses from `Main` (and, for `facts_no_access`, `Other`; for `facts_no_store`, `Filler`)
//    only. For every other class whose Rust changes, its log entries must change too: that is the
//    signal incremental generation needs to rebuild a class Haxe did not re-type. Together the variants
//    change the answer of each of the six questions, and the fixture has an enum unit. The print-time
//    `metal-island` question is pinned here as `0`; `effect-ledger.test.js` checks its `1`.
//    `test/contract/facts_dce` gets the same check under `-dce full`: removing another module's only use
//    of a member changes a constant `Reflect.hasField` and a `#[derive(Debug)]` elsewhere, which only the
//    owner's `shape` explains.
//    Only the rows that carry each scenario are pinned, so adding or removing an incidental question
//    on some lowering path does not break this test.
// 4. Every logged compile re-asks each recorded read by its key at the end (`answerFact`, step 10a) and
//    fails on a different answer. With `-D reflaxe_rust_facts_answer_mutate=<question>` (test only)
//    that check must fail for each question, compiled with a program that records it
//    (the fixture, a variant, `incremental_explain`, or the metal
//    `rust_struct_mutable` snapshot for `struct-mutating`).

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const fixtureRoot = path.join(root, "test", "contract", "facts_read_log");
const dceRoot = path.join(root, "test", "contract", "facts_dce");
const compileTimeoutMs = 300_000;
const factsLog = "facts_read_log.txt";
// Every question `FactReadLog` records (`FactQuery`), except the recorded `output-file`.
const allQuestions = ["any-dynamic-field-name", "child-modules", "class-has-subclass", "crate-visible-field",
  "dynamic-field-name", "enum-holds-null", "generic-needs", "kept-class", "metal-island", "object-target", "overridden-defaults", "overrider-bounds", "program-has-structs", "representation-digest", "shape",
  "stored-field", "struct-inference-input", "struct-kind", "struct-mutating"];

const expectedContractRows = [
  "class:pack.A\tclass-has-subclass\tpack.Base\t1",
  "class:pack.A\tdynamic-field-name\tlabel\t0",
  "enum:pack.E\tchild-modules\tpack::e\t",
  "enum:pack.E\tclass-has-subclass\tpack.Base\t1",
  "--",
  "uses saved value: true",
  "class:memo.UsesInner\tstored-field\tmemo.Inner::x\t0",
  "class:memo.UsesOuter\tclass-has-subclass\tmemo.Outer\t1",
  "class:memo.UsesOuter\tdynamic-field-name\tleaked\t1",
  "class:memo.UsesOuter\tstored-field\tmemo.Inner::x\t0",
  "--",
  "recompute uses saved value: false",
  "recompute entries: 0",
  "--",
  "class:mute.Replays\tstruct-kind\tmute.Shown\t0",
  "class:mute.Unit\tstruct-kind\tmute.UnitShown\t0",
  "--",
  "disabled entries: 0, uses saved value: true",
  "--",
  "class:pause.Later\tshape\tpause.Cached\t1",
  "class:pause.Unit\tshape\tpause.Shown\t1",
  "reads: class:pause.Later pause.Cached, class:pause.Unit pause.Shown",
];

// Rows each variant's log must contain (other rows may come and go).
const fullRows = [
  "class:factslog.Base\tclass-has-subclass\tfactslog.Base\t1",
  "class:factslog.Base\tcrate-visible-field\tfactslog.Base#secret\t1",
  "class:factslog.Base\tany-dynamic-field-name\t*\t1",
  "class:factslog.Base\tdynamic-field-name\tlabel\t1",
  "class:factslog.Tree\tchild-modules\tfactslog::tree\tleaf",
  "enum:factslog.Color\tchild-modules\tfactslog::color\tmixer",
  "class:factslog.Gauge\tstored-field\tfactslog.Gauge::level\t1",
  "class:factslog.Gauge\tclass-has-subclass\tfactslog.Gauge\t1",
  // Asked while the unit's Rust is printed (the output iterator opens the unit again).
  "class:factslog.Base\tmetal-island\tfactslog.Base\t0",
];

// `test/contract/facts_dce` (`-dce full`): `Other` holds the only use of a member another class reads.
const dceVariants = [
  {
    define: "facts_dce_no_extra",
    edited: ["src/factsdce/other.rs"],
    mustChange: ["src/factsdce/asker.rs"],
    rows: [],
  },
  {
    define: "facts_dce_no_callback",
    edited: ["src/factsdce/other.rs"],
    mustChange: ["src/factsdce/holder.rs", "src/factsdce/inner.rs"],
    rows: [],
  },
];

const variants = [
  {
    define: "facts_smaller",
    edited: [],
    mustChange: ["src/factslog/base.rs", "src/factslog/other.rs", "src/factslog/tree.rs", "src/factslog/color.rs"],
    rows: [
      "class:factslog.Base\tclass-has-subclass\tfactslog.Base\t0",
      "class:factslog.Tree\tchild-modules\tfactslog::tree\t",
      "enum:factslog.Color\tchild-modules\tfactslog::color\t",
    ],
  },
  {
    define: "facts_no_access",
    edited: ["src/factslog/other.rs"],
    mustChange: ["src/factslog/base.rs"],
    rows: ["class:factslog.Base\tcrate-visible-field\tfactslog.Base#secret\t0"],
  },
  {
    define: "facts_no_dynamic",
    edited: [],
    mustChange: ["src/factslog/base.rs", "src/factslog/child.rs"],
    rows: ["class:factslog.Base\tany-dynamic-field-name\t*\t0"],
  },
  {
    define: "facts_dynamic_other_name",
    edited: [],
    mustChange: ["src/factslog/base.rs", "src/factslog/child.rs"],
    rows: [
      "class:factslog.Base\tany-dynamic-field-name\t*\t1",
      "class:factslog.Base\tdynamic-field-name\tlabel\t0",
    ],
  },
  {
    define: "facts_no_store",
    edited: ["src/factslog/filler.rs"],
    mustChange: ["src/factslog/gauge.rs"],
    rows: [
      "class:factslog.Gauge\tstored-field\tfactslog.Gauge::level\t0",
      "class:factslog.Gauge\tclass-has-subclass\tfactslog.Gauge\t1",
    ],
  },
  {
    define: "facts_same_default",
    edited: ["src/factslog/filler.rs"],
    mustChange: ["src/factslog/gauge.rs"],
    rows: ["class:factslog.Gauge\toverridden-defaults\tfactslog.Gauge.step/1\t"],
  },
];

function runContract(extraArgs) {
  return spawnSync(process.execPath, [
    path.join("node_modules", "lix", "bin", "haxeshim.js"),
    "-cp", "src",
    "-cp", "std",
    "-cp", "test/compiler",
    "-lib", "reflaxe",
    ...extraArgs,
    "--macro", "FactReadLogContract.run()",
    "--no-output",
  ], { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
}

function checkRecorderContract() {
  const result = runContract([]);
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${result.stdout}${result.stderr}`);
  assert.deepEqual(result.stdout.trimEnd().split("\n"), expectedContractRows, "FactReadLog must record by unit and question");

  for (const [define, unit] of [["facts_contract_conflict", "class:pack.B"], ["facts_contract_conflict_same_unit", "class:pack.A"]]) {
    const conflict = runContract(["-D", define]);
    assert.ifError(conflict.error);
    assert.notEqual(conflict.status, 0, `${define}: a changed answer must stop compilation`);
    const transcript = `${conflict.stdout}${conflict.stderr}`;
    assert.ok(transcript.includes("internal compiler error: whole-program question `class-has-subclass` for `pack.Base` "
      + `was answered \`1\` and later \`0\` (in ${unit})`), `${define}: missing internal error in:\n${transcript}`);
    assert.doesNotMatch(transcript, /conflict not reported/);
  }

  const frameErrors = [
    ["facts_contract_open_frame", "internal compiler error: whole-program read log has 1 cache frame(s) open when unit `class:pack.Late` starts", /open frame not reported/],
    ["facts_contract_stale_frame", "internal compiler error: whole-program read log closed cache frame 0, but only 0 are open", /stale frame not reported/],
    ["facts_contract_muted_unit", "internal compiler error: whole-program read log is muted when unit `class:pack.Muted` starts", /muted unit not reported/],
    ["facts_contract_muted_frame", "internal compiler error: whole-program read log opened a cache frame while muted", /muted frame not reported/],
    ["facts_contract_unmute_underflow", "internal compiler error: whole-program read log `unmute` without a matching `mute`", /unmute underflow not reported/],
    ["facts_contract_paused_unit", "internal compiler error: whole-program read log is paused when unit `class:pack.Paused` starts", /paused unit not reported/],
    ["facts_contract_paused_twice", "internal compiler error: whole-program read log paused twice", /paused twice not reported/],
    ["facts_contract_paused_in_frame", "internal compiler error: whole-program read log paused with 1 cache frame(s) open", /paused in frame not reported/],
  ];
  for (const [define, message, notReported] of frameErrors) {
    const failed = runContract(["-D", define]);
    assert.ifError(failed.error);
    assert.notEqual(failed.status, 0, `${define}: a misused cache frame must stop compilation`);
    const transcript = `${failed.stdout}${failed.stderr}`;
    assert.ok(transcript.includes(message), `${define}: missing internal error in:\n${transcript}`);
    assert.doesNotMatch(transcript, notReported);
  }
}

/** Every generated file by relative path, read as bytes. */
function outputTree(dir) {
  const files = {};
  const walk = (current) => {
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const full = path.join(current, entry.name);
      if (entry.isDirectory()) walk(full);
      else files[path.relative(dir, full).split(path.sep).join("/")] = fs.readFileSync(full);
    }
  };
  walk(dir);
  return files;
}

function compile(cwd, hxml, output, defines) {
  const args = [hxml, "-D", "rust_no_build", "-D", `rust_output=${output}`];
  for (const define of defines) args.push("-D", define);
  const result = spawnSync(haxe, args, { cwd, encoding: "utf8", timeout: compileTimeoutMs });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${path.relative(root, cwd)}/${hxml} (${defines.join(", ") || "no defines"}) failed:\n${result.stdout}${result.stderr}`);
  return outputTree(output);
}

/** Recording must not add, remove or change any generated file other than the log. */
function assertPassive(label, plain, logged) {
  assert.equal(plain[factsLog], undefined, `${label}: ${factsLog} must only be written with -D reflaxe_rust_facts_log`);
  assert.ok(logged[factsLog], `${label}: -D reflaxe_rust_facts_log must write ${factsLog}`);
  assert.deepEqual(Object.keys(logged).filter(file => file !== factsLog).sort(), Object.keys(plain).sort(),
    `${label}: recording must not add or remove generated files`);
  for (const file of Object.keys(plain)) {
    if (file === "_GeneratedFiles.json") continue;
    assert.ok(logged[file].equals(plain[file]), `${label}: ${file} must not change when the read log is recorded`);
  }
}

/** The log lines of the fixture's own units (package `pack`), grouped by unit. */
function fixtureUnits(tree, pack = "factslog") {
  const units = new Map();
  const unitLine = new RegExp(`^((?:class|enum):${pack}\\.[^\\t]+)\\t`);
  for (const line of tree[factsLog].toString("utf8").split("\n")) {
    const match = unitLine.exec(line);
    if (!match) continue;
    if (!units.has(match[1])) units.set(match[1], []);
    units.get(match[1]).push(line);
  }
  return units;
}

/** `class:factslog.tree.Leaf` -> `src/factslog/tree/leaf.rs` (fixture names are single words). */
function unitFile(unit) {
  const segments = unit.slice(unit.indexOf(":") + 1).split(".");
  const name = segments.pop().toLowerCase();
  return `src/${segments.join("/")}/${name}.rs`;
}

function assertRows(label, units, rows) {
  const all = new Set([...units.values()].flat());
  for (const row of rows) assert.ok(all.has(row), `${label}: the read log must contain ${JSON.stringify(row)}`);
}

/**
  Compiles each variant of the fixture at `root` (package `pack`) and checks it against the full build:
  every class whose Rust changed without being edited must show a changed read log.
*/
function checkVariants(root, pack, scratch, full, list) {
  const fullUnits = fixtureUnits(full, pack);
  const fileUnits = new Map([...fullUnits.keys()].map(unit => [unitFile(unit), unit]));
  for (const variant of list) {
    const tree = compile(root, "compile.hxml", path.join(scratch, variant.define), ["reflaxe_rust_facts_log", variant.define]);
    const units = fixtureUnits(tree, pack);
    assertRows(variant.define, units, variant.rows);
    const changed = Object.keys(full).filter(file =>
      file.startsWith(`src/${pack}/`) && tree[file] !== undefined && !tree[file].equals(full[file]));
    for (const file of variant.mustChange) {
      assert.ok(changed.includes(file), `${variant.define}: ${file} should change, or the scenario no longer tests anything`);
    }
    for (const file of changed) {
      if (variant.edited.includes(file)) continue;
      const unit = fileUnits.get(file);
      assert.ok(unit, `${variant.define}: ${file} changed but no log unit maps to it`);
      assert.notDeepEqual(units.get(unit) || [], fullUnits.get(unit),
        `${variant.define}: ${file} changed although its class was not edited, so ${unit}'s read log must show a changed answer`);
    }
  }
}

function checkFixture(scratch) {
  const plain = compile(fixtureRoot, "compile.hxml", path.join(scratch, "plain"), []);
  const full = compile(fixtureRoot, "compile.hxml", path.join(scratch, "full"), ["reflaxe_rust_facts_log"]);
  assertPassive("facts_read_log", plain, full);
  const fullUnits = fixtureUnits(full);
  assertRows("full fixture", fullUnits, fullRows);
  checkVariants(fixtureRoot, "factslog", scratch, full, variants);

  // With `-dce full`, another module decides which members survive; the classes that read those member
  // lists (a constant `Reflect.hasField`, the `#[derive(Debug)]` check) must log the owner's `shape`.
  const dceFull = compile(dceRoot, "compile.hxml", path.join(scratch, "dce-full"), ["reflaxe_rust_facts_log"]);
  checkVariants(dceRoot, "factsdce", scratch, dceFull, dceVariants);

  // Each question must be compared by the end-of-compile check. The sources below record them all: the
  // full fixture, its variants, `incremental_explain` and
  // the metal `rust_struct_mutable` snapshot (`struct-mutating`).
  const explainArgs = ["-cp", path.join(root, "test", "contract", "incremental_explain"), "-lib", "reflaxe.rust", "-main", "incr.Main"];
  const structRoot = path.join(root, "test", "snapshot", "rust_struct_mutable");
  const runSource = (args, output, defines, cwd = args[0] === "compile.hxml" ? fixtureRoot : root) => spawnSync(haxe,
    [...args, "-D", "rust_no_build", "-D", `rust_output=${path.join(scratch, output)}`, ...defines.flatMap(define => ["-D", define])],
    { cwd, encoding: "utf8", timeout: compileTimeoutMs });
  for (const [args, output, cwd] of [[explainArgs, "explain", undefined], [["compile.metal.hxml"], "struct", structRoot]]) {
    const result = runSource(args, output, ["reflaxe_rust_facts_log"], cwd);
    assert.ifError(result.error);
    assert.equal(result.status, 0, `${output} with the read log failed:\n${result.stdout}${result.stderr}`);
  }
  const sources = [
    { args: ["compile.hxml"], output: "full", defines: [] },
    ...variants.map(variant => ({ args: ["compile.hxml"], output: variant.define, defines: [variant.define] })),
    { args: explainArgs, output: "explain", defines: [] },
    { args: ["compile.metal.hxml"], output: "struct", defines: [], cwd: structRoot },
  ];
  const questionsOf = (source) => new Set(fs.readFileSync(path.join(scratch, source.output, factsLog), "utf8").split("\n")
    .filter(line => line).map(line => line.split("\t")[1]));
  const recorded = new Set(sources.flatMap(source => [...questionsOf(source)]));
  recorded.delete("output-file");
  assert.deepEqual([...recorded].sort(), allQuestions, "the compiles must record every question");
  for (const question of allQuestions) {
    const source = sources.find(candidate => questionsOf(candidate).has(question));
    const defines = ["reflaxe_rust_facts_log", `reflaxe_rust_facts_answer_mutate=${question}`, ...source.defines];
    const result = runSource(source.args, `mutate-${question}`, defines, source.cwd);
    assert.ifError(result.error);
    assert.notEqual(result.status, 0, `mutating \`${question}\` answers must fail the end-of-compile check`);
    assert.match(result.stdout + result.stderr, new RegExp(`whole-program question \`${question}\` for \`[^\`]*\` was answered \`[^\`]*\` in [^ ]+ but \`[^\`]*~\` by its key`),
      `mutating \`${question}\`: unexpected failure`);
  }

  const largeCase = path.join(root, "test", "snapshot", "sys_db_mysql_compile");
  assertPassive("sys_db_mysql_compile",
    compile(largeCase, "compile.hxml", path.join(scratch, "large-plain"), []),
    compile(largeCase, "compile.hxml", path.join(scratch, "large-logged"), ["reflaxe_rust_facts_log"]));
}

function main() {
  checkRecorderContract();
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-facts-read-log-"));
  try {
    checkFixture(scratch);
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
  console.log(`[facts-read-log] OK (recorder contract; passive on 2 programs; ${variants.length} variants explained by the log; ${allQuestions.length} questions re-asked by key)`);
}

try {
  main();
} catch (error) {
  console.error(error.message);
  process.exit(1);
}
