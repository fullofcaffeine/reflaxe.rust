#!/usr/bin/env node
"use strict";

// Contract: `-D reflaxe_rust_effect_ledger_log` writes `effect_ledger.txt`, which lists for each lowered
// class, enum, typedef and abstract what its lowering left for end-of-compile output (incremental
// generation step 8d-1, `reflaxe.rust.facts.EffectLedger`). Step 10 will reuse a class's saved Rust
// without lowering it again. It can only do that if each such effect is kept per unit, and the end of
// the compilation reads the merged ledger and nothing else.
//
// 1. The ledger is passive: `test/contract/effect_ledger` is compiled with and without the define, and
//    every generated file except the ledger must be byte-identical.
// 2. The fixture leaves every kind of effect. For each kind, the rows that carry it are pinned to the
//    unit that produced it. Effects of application source are recorded only for application units.
// 3. For each kind, `-D reflaxe_rust_effect_ledger_forget=<kind>` (test only) drops its effects. The
//    output that reads the kind must then change: a report or Cargo.toml differs, or, for owned arrays,
//    the end-of-compile check fails. That shows the output reads the kind from the ledger. The
//    `output-file` value has no reader yet (step 10 adds one), so forgetting it changes only the ledger.
// `test/scripts/module-order-independence.test.js` checks that the ledger does not depend on the order
// classes are lowered in.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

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
  /^class:ledger\.Main\toptimizer-applied\tloop_optimizations\.applied\.array_iter_borrowed\.desugared_for\t3$/,
  /^class:ledger\.Main\toptimizer-skipped\tloop_optimizations\.skipped\.array_iter_borrowed\.desugared_for\.alias_hazard\t1$/,
  /^class:ledger\.Main\tmain\tledger\.Main\t1$/,
  /^class:ledger\.Main\toutput-file\t-\tsrc\/main\.rs$/,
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
  { kind: "optimizer-applied", changes: "optimizer_plan.json" },
  { kind: "optimizer-skipped", changes: "optimizer_plan.json" },
  { kind: "main", changes: "Cargo.toml" },
  { kind: "output-file", changes: null },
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

function run(output, defines) {
  const args = ["compile.hxml", "-D", `rust_output=${output}`];
  for (const define of defines) args.push("-D", define);
  const result = spawnSync(haxe, args, { cwd: fixture, encoding: "utf8", timeout: compileTimeoutMs });
  assert.ifError(result.error);
  return result;
}

function compile(output, defines) {
  const result = run(output, defines);
  assert.equal(result.status, 0, `effect_ledger (${defines.join(", ") || "no defines"}) failed:\n${result.stdout}${result.stderr}`);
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
      const [unit, kind] = row.split("\t");
      if (kind === "app-used-module")
        assert.match(unit, /^(class|enum):ledger\./, `only application units record app-used-module; got: ${row}`);
    }
    // The audit lists each generated box once per occurrence: the sum of the ledger's counts.
    const generatedCount = rows.filter(row => row.split("\t")[1] === "generated-crossing")
      .reduce((sum, row) => sum + Number(row.split("\t")[3]), 0);
    const auditLines = full["representation_crossing_audit.txt"].toString("utf8").split("\n").filter(line => line.startsWith("generated|"));
    assert.equal(auditLines.length, generatedCount, "the crossing audit must list each generated Dynamic box once per counted occurrence");
    for (const { kind } of forgets)
      assert.ok(rows.some(row => row.split("\t")[1] === kind), `the fixture must leave at least one \`${kind}\` effect`);

    const unknown = run(path.join(scratch, "forget-unknown"), ["reflaxe_rust_effect_ledger_forget=no-such-kind"]);
    assert.notEqual(unknown.status, 0, "an unknown forget kind must fail the compile");
    assert.match(unknown.stdout + unknown.stderr, /reflaxe_rust_effect_ledger_forget=no-such-kind names no effect kind/);

    for (const { kind, changes, fails } of forgets) {
      const output = path.join(scratch, `forget-${kind}`);
      const defines = ["reflaxe_rust_effect_ledger_log", `reflaxe_rust_effect_ledger_forget=${kind}`];
      if (fails) {
        const result = run(output, defines);
        assert.notEqual(result.status, 0, `forgetting \`${kind}\` must fail the end-of-compile check`);
        assert.match(result.stdout + result.stderr, fails, `forgetting \`${kind}\`: unexpected failure`);
        continue;
      }
      const forgotten = compile(output, defines);
      assert.ok(!ledgerRows(forgotten).some(row => row.split("\t")[1] === kind), `forgetting \`${kind}\` must drop its rows`);
      const changed = changedFiles(full, forgotten);
      if (changes === null)
        assert.deepEqual(changed, [], `\`${kind}\` has no reader yet, so forgetting it must change only the ledger`);
      else
        assert.ok(changed.includes(changes), `forgetting \`${kind}\` must change ${changes}, which reads it from the ledger; changed: ${changed.join(", ") || "nothing"}`);
    }
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
  console.log(`[effect-ledger] OK (passive; ${pinnedRows.length} pinned rows; ${forgets.length} kinds each reach their output)`);
}

try {
  main();
} catch (error) {
  console.error(error.message);
  process.exit(1);
}
