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
// each class's lowering asked. It must not depend on order either, or a class's log would miss a question
// it depends on. Shared caches still hide some questions from the second class that asks
// (haxe_rust-cddt.5); `knownLogOrderDifferences` lists those fixtures until that is fixed.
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
];

// Fixtures whose read log still differs between orders, with the reason. The Rust must still match. Remove
// an entry when its logs match; the test fails if a listed log stops differing.
const knownLogOrderDifferences = new Map([
  ["sys_db_mysql_compile/compile.hxml",
    "the Rust type cache answers class-has-subclass for the first class that converts a type (haxe_rust-cddt.5)"],
]);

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
  const cwd = path.join(root, "test", "snapshot", fixture);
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
      const normal = compile(fixture, hxml, path.join(caseDir, "normal"), ["reflaxe_rust_facts_log"]);
      assert.doesNotMatch(normal.stderr, reverseNotice, `${label}: the default order must not report a reversal`);
      const reversed = compile(fixture, hxml, path.join(caseDir, "reversed"), ["reflaxe_rust_reverse_module_order", "reflaxe_rust_facts_log"]);
      const notice = reverseNotice.exec(reversed.stderr);
      assert.ok(notice, `${label}: the reversed compile must report the reversal on stderr; got:\n${reversed.stderr}`);
      assert.ok(Number(notice[1]) > 1, `${label}: the reversal must cover more than one module type`);

      const normalFiles = Object.keys(normal.tree).sort();
      assert.deepEqual(Object.keys(reversed.tree).sort(), normalFiles, `${label}: both orders must write the same files`);
      assert.ok(normalFiles.includes(factsLog), `${label}: -D reflaxe_rust_facts_log must write ${factsLog}`);
      for (const file of normalFiles) {
        if (file === factsLog) continue;
        assert.ok(reversed.tree[file] === normal.tree[file], `${label}: ${file} differs when modules are lowered in reverse order`);
      }
      const logsMatch = reversed.tree[factsLog] === normal.tree[factsLog];
      if (knownLogOrderDifferences.has(label)) {
        assert.ok(!logsMatch, `${label}: its read logs now match in both orders; remove it from knownLogOrderDifferences`);
      } else {
        assert.ok(logsMatch, `${label}: ${factsLog} differs between orders, so some class's log misses a whole-program `
          + "question it depends on, usually because a shared cache answered it for an earlier class (haxe_rust-cddt.5). "
          + "Fix the cache, or list the fixture in knownLogOrderDifferences with the reason.");
      }
      fs.rmSync(caseDir, { recursive: true, force: true });
    }
    console.log(`[module-order-independence] OK (${fixtures.length} compilations, both orders; `
      + `${fixtures.length - knownLogOrderDifferences.size} with identical read logs)`);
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
