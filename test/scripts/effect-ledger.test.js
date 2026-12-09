#!/usr/bin/env node
"use strict";

// Contract: `-D reflaxe_rust_effect_ledger_log` writes `effect_ledger.txt`, which lists for each lowered
// class, enum, typedef and abstract what its lowering left for end-of-compile output (incremental
// generation step 8d-1, `reflaxe.rust.facts.EffectLedger`). Step 10 will reuse a class's saved Rust
// without lowering it again. It can only do that if each such effect is kept per unit, and the end of
// the compilation reads the merged ledger and nothing else.
//
// 1. The ledger is passive: `test/contract/effect_ledger` is compiled with and without the define, and
//    every generated file except the ledger must be byte-identical. Its `compile.metal.hxml` program
//    adds the one kind the portable program cannot leave: raw Rust expressions in metal-checked code.
//    Its `compile.island.hxml` program has a metal island, read while each unit is printed: the read
//    log's `metal-island` answer is `1` for both enums of the island module, one of them only because
//    the other carries `@:rustMetal`.
// 2. The fixture leaves every kind of effect. For each kind, the rows that carry it are pinned to the
//    unit that produced it. Effects of application source are recorded only for application units.
//    Effects of the print-time passes (step 8d-2) belong to the unit whose Rust was printed. Each
//    `printed` value must be the length and SHA-256 of the file on disk, and `rust-source-map.json` is
//    joined from the units' `source-map` values: each row's length and MD5 must be those of its file's
//    entry in the document. Its `compile.shared.hxml` program has two units that print one file
//    (`src/main.rs`, haxe_rust-14ou); the file is recorded once.
//    Each saved Dynamic crossing use (`crossing-use`) is recorded by the unit that lowered it, and the
//    crossing audit's consumed and replayed counts add up to those uses. In `compile.replay.hxml` one
//    span saves two actions that three classes emit; each action is consumed once and replayed twice.
// 3. For each kind, `-D reflaxe_rust_effect_ledger_forget=<kind>` (test only) drops its effects. The
//    output that reads the kind must then change: a report or Cargo.toml differs, or, for owned arrays
//    and crossing uses, the end-of-compile check fails. That shows the output reads the kind from the ledger. The
//    `output-file` value has no reader yet (step 10 adds one), so forgetting it changes only the ledger.
// 4. Warnings (step 8d-3b): a unit's own warnings go through `EffectLedger.warning` and are recorded in
//    the unit. With `-D rust_debug_metal_raw` the metal program records its raw-expression warning in
//    `class:.Main`; forgetting `warning` changes only the ledger (step 10 will replay it). The macro
//    contract `EffectLedgerWarningContract` checks that a `once` warning is shown once but recorded by
//    every unit that meets it, and that a cache frame which saw an effect cannot be kept. In
//    `compile.coretype.hxml` a cached class-trait method slot meets the unmapped-`@:coreType` warning;
//    the warning rows must be the same in both class orders, and each position is shown once. A source check
//    fails on any other `Context.warning(` or `RustDiagnostic.warning(` call in `src/` that is not
//    marked `// effect-ledger: request-level`.
// `test/scripts/module-order-independence.test.js` checks that the ledger does not depend on the order
// classes are lowered in.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");
const crypto = require("node:crypto");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const fixture = path.join(root, "test", "contract", "effect_ledger");
const compileTimeoutMs = 300_000;
const ledgerLog = "effect_ledger.txt";

// Rows the full fixture's ledger must contain (others may come and go).
const pinnedRows = [
  /^class:ledger\.ChildB\tused-module\tledger\.Base\t1$/,
  /^class:ledger\.Main\tapp-used-module\trust\.Option\t1$/,
  /^class:ledger\.Main\towned-array\tledger\/Main\.hx:\d+-\d+:items\t1$/,
  /^class:ledger\.Main\towned-array\tledger\/Main\.hx:\d+-\d+:numbers\t1$/,
  /^class:ledger\.Point\tvalue-struct\tledger\.Point\t1$/,
  /^class:ledger\.Main\tgenerated-crossing\tcompiler-number\|dynamic-operator-result\t2$/,
  /^class:ledger\.ChildA\tcrossing-use\tconstructor-output:ledger\.ChildA\|ledger\.Base\|ledger\/Base\.hx\|\d+\|\d+\|dynamic\|Int\|[^\t]*\|0\t1$/,
  /^class:ledger\.Main\tcrossing-use\t\|ledger\.Main\|ledger\/Main\.hx\|\d+\|\d+\|dynamic\|String\|nullable_string_compat\|[^\t]*\|0\t1$/,
  /^class:ledger\.Main\toptimizer-applied\tloop_optimizations\.applied\.array_iter_borrowed\.desugared_for\t3$/,
  /^class:ledger\.Main\toptimizer-skipped\tloop_optimizations\.skipped\.array_iter_borrowed\.desugared_for\.alias_hazard\t1$/,
  /^class:ledger\.Main\toptimizer-applied\tclone_elision\.applied\.last_use_match_scrutinee\t2$/,
  /^class:ledger\.ChildB\toptimizer-skipped\tclone_elision\.skipped\.last_use_dynamic_from\.shadowed_binding\t1$/,
  /^class:ledger\.Main\tmain\tledger\.Main\t1$/,
  /^class:ledger\.Main\toutput-file\t-\tsrc\/main\.rs$/,
  /^class:ledger\.Main\tprinted\tsrc\/main\.rs\t\d+:[0-9a-f]{64}$/,
  /^class:ledger\.Main\tsource-map\tsrc\/main\.rs\t<\d+ chars, md5 [0-9a-f]{12}>$/,
  /^enum:ledger\.Mode\toutput-file\t-\tsrc\/ledger\/mode\.rs$/,
  /^abstract:\.Int\tused-module\tStdTypes\.Int\t1$/,
];

// What must change when each kind is forgotten: a generated file that differs or disappears, or a
// compile error.
const forgets = [
  { kind: "used-module", changes: "runtime_plan.json" },
  { kind: "app-used-module", changes: "contract_report.json" },
  { kind: "owned-array", fails: /saved owned local array `(items|numbers)` was never declared during lowering/ },
  { kind: "value-struct", changes: "value_struct_inference.txt" },
  { kind: "generated-crossing", changes: "representation_crossing_audit.txt" },
  { kind: "crossing-use", fails: /saved Dynamic crossing action \d+ \([^)]*\) was never consumed during lowering/ },
  { kind: "optimizer-applied", changes: "optimizer_plan.json" },
  { kind: "optimizer-skipped", changes: "optimizer_plan.json" },
  { kind: "main", changes: "Cargo.toml" },
  { kind: "output-file", changes: null },
  { kind: "source-map", changes: "rust-source-map.json" },
  { kind: "printed", changes: null },
];

// The metal program: its raw expression is counted by a print-time pass.
const metalRows = [/^class:\.Main\traw-expr\tMain\t1$/];
const metalForgets = [{ kind: "raw-expr", changes: "metal_report.json" }];

// The island program's read log (`-D reflaxe_rust_facts_log`).
const islandFactRows = [
  "enum:.FastToken\tmetal-island\tFast\t1",
  "enum:.FastMode\tmetal-island\tFast\t1",
  "class:.Main\tmetal-island\tMain\t0",
];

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

function run(output, defines, hxml = "compile.hxml") {
  const args = [hxml, "-D", `rust_output=${output}`];
  for (const define of defines) args.push("-D", define);
  const result = spawnSync(haxe, args, { cwd: fixture, encoding: "utf8", timeout: compileTimeoutMs });
  assert.ifError(result.error);
  return result;
}

function compile(output, defines, hxml = "compile.hxml") {
  const result = run(output, defines, hxml);
  assert.equal(result.status, 0, `effect_ledger/${hxml} (${defines.join(", ") || "no defines"}) failed:\n${result.stdout}${result.stderr}`);
  return outputTree(output);
}

function ledgerRows(tree) {
  assert.ok(tree[ledgerLog], `-D reflaxe_rust_effect_ledger_log must write ${ledgerLog}`);
  return tree[ledgerLog].toString("utf8").split("\n").filter(line => line.length > 0);
}

/** Files other than the ledger that differ between two trees (a file missing on one side differs). */
function changedFiles(a, b) {
  const names = new Set([...Object.keys(a), ...Object.keys(b)]);
  names.delete(ledgerLog);
  names.delete("_GeneratedFiles.json");
  return [...names].filter(name => !(a[name] && b[name] && a[name].equals(b[name]))).sort();
}

function main() {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-effect-ledger-"));
  try {
    const plain = compile(path.join(scratch, "plain"), []);
    const full = compile(path.join(scratch, "full"), ["reflaxe_rust_effect_ledger_log"]);
    assert.equal(plain[ledgerLog], undefined, `${ledgerLog} must only be written with -D reflaxe_rust_effect_ledger_log`);
    assert.deepEqual(changedFiles(plain, full), [], "recording the ledger must not change any other generated file");

    const rows = ledgerRows(full);
    for (const pattern of pinnedRows)
      assert.ok(rows.some(row => pattern.test(row)), `${ledgerLog} must contain a row matching ${pattern}; got:\n${rows.join("\n")}`);
    for (const row of rows) {
      const [unit, kind, key, value] = row.split("\t");
      if (kind === "app-used-module")
        assert.match(unit, /^(class|enum):ledger\./, `only application units record app-used-module; got: ${row}`);
    }
    checkPrintedFiles(full, rows);
    // The audit lists each generated box once per occurrence: the sum of the ledger's counts.
    const generatedCount = rows.filter(row => row.split("\t")[1] === "generated-crossing")
      .reduce((sum, row) => sum + Number(row.split("\t")[3]), 0);
    const auditLines = full["representation_crossing_audit.txt"].toString("utf8").split("\n").filter(line => line.startsWith("generated|"));
    assert.equal(auditLines.length, generatedCount, "the crossing audit must list each generated Dynamic box once per counted occurrence");
    checkCrossingUses(full, rows);
    for (const { kind } of forgets)
      assert.ok(rows.some(row => row.split("\t")[1] === kind), `the fixture must leave at least one \`${kind}\` effect`);

    const unknown = run(path.join(scratch, "forget-unknown"), ["reflaxe_rust_effect_ledger_forget=no-such-kind"]);
    assert.notEqual(unknown.status, 0, "an unknown forget kind must fail the compile");
    assert.match(unknown.stdout + unknown.stderr, /reflaxe_rust_effect_ledger_forget=no-such-kind names no effect kind/);

    checkForgets(scratch, full, forgets, "compile.hxml");

    const metalPlain = compile(path.join(scratch, "metal-plain"), [], "compile.metal.hxml");
    const metal = compile(path.join(scratch, "metal"), ["reflaxe_rust_effect_ledger_log"], "compile.metal.hxml");
    assert.deepEqual(changedFiles(metalPlain, metal), [], "recording the ledger must not change the metal program's files");
    const metalLedger = ledgerRows(metal);
    for (const pattern of metalRows)
      assert.ok(metalLedger.some(row => pattern.test(row)), `the metal program's ledger must contain a row matching ${pattern}; got:\n${metalLedger.join("\n")}`);
    checkForgets(scratch, metal, metalForgets, "compile.metal.hxml");
    checkPrintedFiles(metal, metalLedger);
    checkWarnings(scratch);

    const replay = compile(path.join(scratch, "replay"), ["reflaxe_rust_effect_ledger_log"], "compile.replay.hxml");
    const replayRows = ledgerRows(replay);
    const replayUserLines = checkCrossingUses(replay, replayRows);
    assert.equal(replayUserLines.length, 4, `the replay program must save two actions in each of two spans; got:\n${replayUserLines.join("\n")}`);
    for (const line of replayUserLines)
      assert.match(line, /\|consumed=1\|replayed=2\|/, `each action of a replayed span must be consumed once and replayed twice; got: ${line}`);
    for (const unit of ["class:.Base", "class:.ChildA", "class:.ChildB"])
      assert.equal(replayRows.filter(row => row.startsWith(unit + "\tcrossing-use\t")).length, 4,
        `${unit} must record a use of both actions of both spans`);

    const shared = compile(path.join(scratch, "shared"), ["reflaxe_rust_effect_ledger_log"], "compile.shared.hxml");
    const sharedRows = ledgerRows(shared);
    const writers = sharedRows.filter(row => /^[^\t]+\toutput-file\t-\tsrc\/main\.rs$/.test(row));
    assert.equal(writers.length, 2, `two units must write src/main.rs in the shared program; got:\n${writers.join("\n")}`);
    const printedMain = sharedRows.filter(row => /^[^\t]+\tprinted\tsrc\/main\.rs\t/.test(row));
    assert.equal(printedMain.length, 1, "a file printed by two units must be recorded once");
    checkPrintedFiles(shared, sharedRows);

    const island = compile(path.join(scratch, "island"), ["reflaxe_rust_effect_ledger_log", "reflaxe_rust_facts_log"], "compile.island.hxml");
    const islandFacts = island["facts_read_log.txt"].toString("utf8").split("\n");
    for (const row of islandFactRows)
      assert.ok(islandFacts.includes(row), `the island program's read log must contain \`${row}\`; got:\n${islandFacts.join("\n")}`);
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
  console.log(`[effect-ledger] OK (passive; ${pinnedRows.length + metalRows.length} pinned rows; ${forgets.length + metalForgets.length} kinds each reach their output)`);
}

/** Step 8d-3b: recorded warnings, the warning contract, the cached-effect rule and the source check. */
function checkWarnings(scratch) {
  const debugDefines = ["reflaxe_rust_effect_ledger_log", "rust_debug_metal_raw"];
  const warned = run(path.join(scratch, "metal-warning"), debugDefines, "compile.metal.hxml");
  assert.equal(warned.status, 0, `the metal program with rust_debug_metal_raw failed:\n${warned.stdout}${warned.stderr}`);
  const warnedTree = outputTree(path.join(scratch, "metal-warning"));
  const warningRows = ledgerRows(warnedTree).filter(row => row.split("\t")[1] === "warning");
  assert.equal(warningRows.length, 1, `the metal program must record one warning; got:\n${warningRows.join("\n")}`);
  assert.match(warningRows[0], /^class:\.Main\twarning\tmetal\/Main\.hx:\d+-\d+\tmetal raw expr \[Main\] /);
  const forgot = run(path.join(scratch, "metal-warning-forget"), [...debugDefines, "reflaxe_rust_effect_ledger_forget=warning"], "compile.metal.hxml");
  assert.equal(forgot.status, 0, `forgetting warnings failed:\n${forgot.stdout}${forgot.stderr}`);
  assert.match(forgot.stdout + forgot.stderr, /metal raw expr \[Main\]/, "a forgotten warning must still be shown");
  const forgotTree = outputTree(path.join(scratch, "metal-warning-forget"));
  assert.ok(!ledgerRows(forgotTree).some(row => row.split("\t")[1] === "warning"), "forgetting warnings must drop their rows");
  assert.deepEqual(changedFiles(warnedTree, forgotTree), [], "forgetting warnings must change only the ledger until step 10 replays them");

  const contract = (entry) => spawnSync(haxe, ["-cp", "src", "-cp", "test/compiler", "-D", "reflaxe_runtime", "--macro", `EffectLedgerWarningContract.${entry}()`, "--no-output"],
    { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
  const result = contract("run");
  assert.ifError(result.error);
  const output = result.stdout + result.stderr;
  assert.equal(result.status, 0, `the warning contract failed:\n${output}`);
  const dump = result.stdout.split("\n").filter(line => line.includes("\twarning\t"));
  assert.deepEqual(dump, [
    "class:A\twarning\ttest/compiler/EffectLedgerWarningContract.hx:0-6\tcontract plain warning",
    "class:A\twarning\ttest/compiler/EffectLedgerWarningContract.hx:0-6\tonce contract once warning",
    "class:B\twarning\ttest/compiler/EffectLedgerWarningContract.hx:0-6\tonce contract once warning",
    "request\twarning\ttest/compiler/EffectLedgerWarningContract.hx:0-6\tcontract outside warning",
  ], "each unit records a once warning it meets, once; a warning outside any unit is listed under `request`");
  const shown = (message) => output.split("\n").filter(line => line.includes(" : Warning : " + message)).length;
  assert.equal(shown("contract once warning"), 1, `a once warning must be shown once per compilation:\n${output}`);
  assert.equal(shown("contract plain warning"), 1, "a plain warning must be shown");
  assert.equal(shown("contract outside warning"), 1, "a warning outside any unit must be shown");
  assert.equal(shown("contract forgotten warning"), 1, "a forgotten warning must still be shown");
  assert.match(result.stdout, /frames-ok/);
  const kept = contract("keepFrameWithEffect");
  assert.notEqual(kept.status, 0, "keeping a cache frame that saw an effect must stop the compile");
  assert.match(kept.stdout + kept.stderr, /cache `contract` kept a value whose computation recorded an effect/);

  const coreTypeRows = {};
  for (const [order, defines] of [["forward", []], ["reversed", ["reflaxe_rust_reverse_module_order"]]]) {
    const dir = path.join(scratch, `coretype-${order}`);
    const result = run(dir, ["reflaxe_rust_effect_ledger_log", "reflaxe_rust_facts_log", ...defines], "compile.coretype.hxml");
    assert.equal(result.status, 0, `the coretype program (${order}) failed:\n${result.stdout}${result.stderr}`);
    const rows = ledgerRows(outputTree(dir)).filter(row => row.split("\t")[1] === "warning");
    const positions = new Set(rows.map(row => row.split("\t")[2]));
    const shownCoreType = (result.stdout + result.stderr).split("\n").filter(line => line.includes(" : Warning : Rust backend: unmapped @:coreType")).length;
    assert.ok(positions.size >= 3, `the coretype program must warn at the three overriding methods; got:\n${rows.join("\n")}`);
    assert.equal(shownCoreType, positions.size, `each unmapped @:coreType position must be shown once (${order})`);
    coreTypeRows[order] = rows;
  }
  assert.deepEqual(coreTypeRows.reversed, coreTypeRows.forward, "the recorded warnings must not depend on the order classes are lowered in");
  assert.ok(new Set(coreTypeRows.forward.map(row => row.split("\t")[0])).size >= 3, "several units must record the warnings they meet");

  // Source check: a unit's warning must go through the sink, or step 10 could not raise it again.
  const allowedFiles = new Set(["src/reflaxe/rust/facts/EffectLedger.hx", "src/reflaxe/rust/RustDiagnostic.hx"]);
  const unmarked = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(path.join(root, dir), { withFileTypes: true })) {
      const rel = `${dir}/${entry.name}`;
      if (entry.isDirectory()) walk(rel);
      else if (entry.name.endsWith(".hx") && !allowedFiles.has(rel))
        fs.readFileSync(path.join(root, rel), "utf8").split("\n").forEach((line, index) => {
          if (/\b(Context|RustDiagnostic)\.warning\(/.test(line) && !line.trim().startsWith("//") && !line.includes("// effect-ledger: request-level"))
            unmarked.push(`${rel}:${index + 1}: ${line.trim()}`);
        });
    }
  };
  walk("src");
  assert.deepEqual(unmarked, [], "a warning call in src/ must use EffectLedger.warning or be marked `// effect-ledger: request-level`");
}

/**
	Every recorded use of a saved Dynamic action is its consumption or a replay in the crossing audit.
	Returns the audit's `user|` lines.
*/
function checkCrossingUses(tree, rows) {
  const useCount = rows.filter(row => row.split("\t")[1] === "crossing-use").reduce((sum, row) => sum + Number(row.split("\t")[3]), 0);
  const userLines = tree["representation_crossing_audit.txt"].toString("utf8").split("\n").filter(line => line.startsWith("user|"));
  const auditUses = userLines.reduce((sum, line) => sum + Number(/\|consumed=(\d+)\|/.exec(line)[1]) + Number(/\|replayed=(\d+)\|/.exec(line)[1]), 0);
  assert.ok(userLines.length > 0, "the program must save user Dynamic crossing actions");
  assert.equal(auditUses, useCount, "the audit's consumed and replayed counts must add up to the recorded crossing uses");
  return userLines;
}

/**
	Each `printed` row must give the length and SHA-256 of the written file, and each `source-map` row the
	length and MD5 of that file's entry in `rust-source-map.json`.
*/
function checkPrintedFiles(tree, rows) {
  const documentFiles = JSON.parse(tree["rust-source-map.json"].toString("utf8")).files;
  const entries = new Map(documentFiles.map(file => [file.generatedFile, JSON.stringify(file)]));
  let sourceMapRows = 0;
  for (const row of rows) {
    const [, kind, key, value] = row.split("\t");
    if (kind === "printed") {
      assert.ok(tree[key], `a \`printed\` row names ${key}, which was not written`);
      const actual = tree[key].length + ":" + crypto.createHash("sha256").update(tree[key]).digest("hex");
      assert.equal(value, actual, `the \`printed\` value of ${key} must be the length and SHA-256 of the written file`);
    } else if (kind === "source-map") {
      sourceMapRows++;
      const entry = entries.get(key);
      assert.ok(entry !== undefined, `a \`source-map\` row names ${key}, which rust-source-map.json does not list`);
      const expected = `<${entry.length} chars, md5 ${crypto.createHash("md5").update(entry).digest("hex").slice(0, 12)}>`;
      assert.equal(value, expected, `the \`source-map\` value of ${key} must be its entry in rust-source-map.json`);
    }
  }
  assert.equal(sourceMapRows, documentFiles.length, "rust-source-map.json must list exactly the files with a `source-map` row");
}

/** Compiles once per kind with that kind forgotten and checks the output that reads it changes. */
function checkForgets(scratch, full, list, hxml) {
  for (const { kind, changes, fails } of list) {
    const output = path.join(scratch, `forget-${kind}`);
    const defines = ["reflaxe_rust_effect_ledger_log", `reflaxe_rust_effect_ledger_forget=${kind}`];
    if (fails) {
      const result = run(output, defines, hxml);
      assert.notEqual(result.status, 0, `forgetting \`${kind}\` must fail the end-of-compile check`);
      assert.match(result.stdout + result.stderr, fails, `forgetting \`${kind}\`: unexpected failure`);
      continue;
    }
    const forgotten = compile(output, defines, hxml);
    assert.ok(!ledgerRows(forgotten).some(row => row.split("\t")[1] === kind), `forgetting \`${kind}\` must drop its rows`);
    const changed = changedFiles(full, forgotten);
    if (changes === null)
      assert.deepEqual(changed, [], `\`${kind}\` has no reader yet, so forgetting it must change only the ledger`);
    else
      assert.ok(changed.includes(changes), `forgetting \`${kind}\` must change ${changes}, which reads it from the ledger; changed: ${changed.join(", ") || "nothing"}`);
  }
}

try {
  main();
} catch (error) {
  console.error(error.message);
  process.exit(1);
}
