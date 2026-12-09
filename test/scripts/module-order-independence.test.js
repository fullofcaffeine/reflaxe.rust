#!/usr/bin/env node
"use strict";

// Contract: the Rust written for a program does not depend on the order in which the compiler lowers its
// classes and enums. Incremental generation under the compile server (haxe_rust-qpam) will lower only the
// modules an edit re-typed and reuse the saved text of the rest. That needs a module's text not to depend
// on which modules were lowered before it in the same request; this test checks that necessary condition.
//
// `-D reflaxe_rust_reverse_module_order` reverses Haxe's module list in the order Reflaxe lowers classes in
// and in every scan of `Context.getAllModuleTypes()` (`ProgramModules.all()`; lists Haxe hands to
// `onAfterTyping` callbacks only fill sets and are not reversed). It reports the reversal on stderr. Each fixture below is compiled cold both ways; every generated file must be
// byte-identical. The fixtures cover inheritance, interfaces, generics, enums, reflection, a
// type-parameter path collision, Dynamic in both profiles, and larger programs (24-42 emitted modules)
// that also write the value-struct inference and facade contract reports.
//
// Both compiles also write `facts_read_log.txt` (`-D reflaxe_rust_facts_log`): the whole-program questions
// each class's lowering asked. It must not depend on order either. When it does, a shared cache answered a
// question for whichever class computed the value first and hid it from the classes that reused it; such
// a cache must save its reads with the value and replay them on a hit (`FactReadLog.openFrame`).
//
// Module order cannot reveal a cache that is filled before lowering starts (for example by the
// representation analysis): every class then hits it in either order. So each fixture is compiled a
// third time with `-D reflaxe_rust_facts_no_memo`, under which the framed caches never answer from a
// stored value and every read is made again where it is needed. Its Rust and read log must equal the
// normal build's: a missing log row means a cache hit does not replay a read its value depends on.
// This covers only caches whose hits go through `FactReadLog.useSaved`. A shared cache that was never
// wrapped answers the same way in both builds; only the order comparison above (for caches filled
// during lowering) and review can find it.
//
// All three compiles also write `effect_ledger.txt` (`-D reflaxe_rust_effect_ledger_log`): what each class
// left for end-of-compile output (used module paths, owned arrays, optimizer counters and so on;
// `EffectLedger`). It must be identical in all three too. When it is not, an effect is credited to
// whichever class computed a shared value first, and a reused class would not supply it.
//
// Before compiling, the test checks that no source file except `ProgramModules` calls
// `Context.getAllModuleTypes()`, so the reversal reaches every scan.
//
// What it does not cover (later qpam steps): reversal still lowers every module, so files that collect
// contributions from all modules (runtime features, consumed Dynamic crossings, the crate root, the
// source map) always see the full set. Reusing saved modules needs their effects replayed; step 10's
// `reflaxe_rust_incremental_check` compares that against full generation.
// Two classes that map to the same Rust module name are rejected (HXRS-CARGO-CRATE-IDENTITY-CONFLICT)
// with the same message in both orders, so no fixture covers that case.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const compileTimeoutMs = 300_000;
const reverseNotice = /^reflaxe_rust_reverse_module_order: lowering (\d+) module types in reverse order$/m;
const factsLog = "facts_read_log.txt";
const ledgerLog = "effect_ledger.txt";
const moduleListProvider = path.join("src", "reflaxe", "rust", "facts", "ProgramModules.hx");

const fixtures = [
  ["inheritance_override", "compile.hxml"],
  ["generics_inheritance", "compile.hxml"],
  ["generics_interface", "compile.hxml"],
  ["interface_basic", "compile.hxml"],
  ["enum_switch", "compile.hxml"],
  ["reflect_basic", "compile.hxml"],
  ["type_parameter_path_collision_class_first", "compile.hxml"],
  ["dynamic_string_members", "compile.hxml"],
  ["dynamic_string_members", "compile.metal.hxml"],
  ["inferred_value_struct", "compile.hxml"],
  ["portable_facade_contract_report", "compile.hxml"],
  ["tui_todo", "compile.hxml"],
  ["haxe_crypto_smoke", "compile.hxml"],
  ["sys_db_mysql_compile", "compile.hxml"],
  // A class and an extern share one read-log key; the end-of-compile self-check must not depend on order.
  ["contract/module_order_native_collision", "compile.hxml"],
];

/** Source text with comments blanked out, keeping line breaks so line numbers stay right. */
function withoutComments(source) {
  const blank = (text) => text.replace(/[^\n]/g, " ");
  return source.replace(/\/\*[\s\S]*?\*\//g, blank).replace(/\/\/[^\n]*/g, blank);
}

/** Fails when a source file other than `ProgramModules` reads Haxe's module list directly. */
function assertOneModuleListProvider() {
  const direct = /\bgetAllModuleTypes\b/;
  const offenders = [];
  const walk = (dir) => {
    for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
      const full = path.join(dir, entry.name);
      if (entry.isDirectory()) walk(full);
      else if (entry.name.endsWith(".hx") && path.relative(root, full) !== moduleListProvider) {
        const lines = withoutComments(fs.readFileSync(full, "utf8")).split("\n");
        lines.forEach((line, index) => {
          if (direct.test(line)) offenders.push(`${path.relative(root, full)}:${index + 1}`);
        });
      }
    }
  };
  walk(path.join(root, "src"));
  assert.deepEqual(offenders, [],
    "read the module list through ProgramModules.all() so -D reflaxe_rust_reverse_module_order reaches every scan");
}

/** Every generated file by relative path, read as bytes. */
function outputTree(dir) {
  const files = {};
  const walk = (current) => {
    for (const entry of fs.readdirSync(current, { withFileTypes: true })) {
      const full = path.join(current, entry.name);
      if (entry.isDirectory()) walk(full);
      else files[path.relative(dir, full)] = fs.readFileSync(full).toString("base64");
    }
  };
  walk(dir);
  return files;
}

function compile(fixture, hxml, output, extraDefines) {
  // Fixtures are snapshot cases unless named by their path under `test/`.
  const cwd = path.join(root, "test", fixture.startsWith("contract/") ? fixture : path.join("snapshot", fixture));
  const args = [hxml, "-D", "rust_no_build", "-D", `rust_output=${output}`];
  for (const define of extraDefines) args.push("-D", define);
  const result = spawnSync(haxe, args, { cwd, encoding: "utf8", timeout: compileTimeoutMs });
  assert.ifError(result.error);
  assert.equal(result.status, 0, `${fixture}/${hxml} failed:\n${result.stdout}${result.stderr}`);
  return { tree: outputTree(output), stderr: result.stderr };
}

function main() {
  const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-module-order-"));
  try {
    assertOneModuleListProvider();
    for (const [fixture, hxml] of fixtures) {
      const label = `${fixture}/${hxml}`;
      const caseDir = path.join(scratch, label.replace(/[\/.]/g, "_"));
      const normal = compile(fixture, hxml, path.join(caseDir, "normal"), ["reflaxe_rust_facts_log", "reflaxe_rust_effect_ledger_log"]);
      assert.doesNotMatch(normal.stderr, reverseNotice, `${label}: the default order must not report a reversal`);
      const reversed = compile(fixture, hxml, path.join(caseDir, "reversed"), ["reflaxe_rust_reverse_module_order", "reflaxe_rust_facts_log", "reflaxe_rust_effect_ledger_log"]);
      const notice = reverseNotice.exec(reversed.stderr);
      assert.ok(notice, `${label}: the reversed compile must report the reversal on stderr; got:\n${reversed.stderr}`);
      assert.ok(Number(notice[1]) > 1, `${label}: the reversal must cover more than one module type`);

      const recomputed = compile(fixture, hxml, path.join(caseDir, "recomputed"), ["reflaxe_rust_facts_no_memo", "reflaxe_rust_facts_log", "reflaxe_rust_effect_ledger_log"]);

      const normalFiles = Object.keys(normal.tree).sort();
      assert.deepEqual(Object.keys(reversed.tree).sort(), normalFiles, `${label}: both orders must write the same files`);
      assert.ok(normalFiles.includes(factsLog), `${label}: -D reflaxe_rust_facts_log must write ${factsLog}`);
      assert.ok(normalFiles.includes(ledgerLog), `${label}: -D reflaxe_rust_effect_ledger_log must write ${ledgerLog}`);
      for (const file of normalFiles) {
        if (file === factsLog || file === ledgerLog) continue;
        assert.ok(reversed.tree[file] === normal.tree[file], `${label}: ${file} differs when modules are lowered in reverse order`);
      }
      assert.ok(reversed.tree[factsLog] === normal.tree[factsLog], `${label}: ${factsLog} differs between orders, so some `
        + "class's log misses a whole-program question it depends on, usually because a shared cache answered it for "
        + "an earlier class. Save the reads with the cached value and replay them on a hit (FactReadLog.openFrame).");
      assert.ok(reversed.tree[ledgerLog] === normal.tree[ledgerLog], `${label}: ${ledgerLog} differs between orders, so an `
        + "effect is credited to whichever class happened to compute it first, usually through a shared cache. Record it "
        + "for every unit that uses the cached value (EffectLedger.add on the hit path too).");
      assert.deepEqual(Object.keys(recomputed.tree).sort(), normalFiles, `${label}: -D reflaxe_rust_facts_no_memo must write the same files`);
      for (const file of normalFiles) {
        if (file === factsLog || file === ledgerLog) continue;
        assert.ok(recomputed.tree[file] === normal.tree[file], `${label}: ${file} differs when framed caches recompute every value`);
      }
      assert.ok(recomputed.tree[factsLog] === normal.tree[factsLog], `${label}: ${factsLog} differs when framed caches recompute `
        + "every value (-D reflaxe_rust_facts_no_memo), so a cache hit does not replay a read its value depends on. Wrap "
        + "the computation in FactReadLog.openFrame/closeFrame and route the hit through FactReadLog.useSaved.");
      assert.ok(recomputed.tree[ledgerLog] === normal.tree[ledgerLog], `${label}: ${ledgerLog} differs when framed caches `
        + "recompute every value, so a cache hit skips an effect its value would record. Record it on the hit path too.");
      fs.rmSync(caseDir, { recursive: true, force: true });
    }
    console.log(`[module-order-independence] OK (${fixtures.length} compilations, both orders and with caches recomputing, identical Rust, read logs and effect ledgers)`);
  } finally {
    fs.rmSync(scratch, { recursive: true, force: true });
  }
}

try {
  main();
} catch (error) {
  console.error(error.message);
  process.exit(1);
}
