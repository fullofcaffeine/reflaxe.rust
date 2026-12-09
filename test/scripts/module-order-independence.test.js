#!/usr/bin/env node
"use strict";

// Contract: the Rust written for a program does not depend on the order in which the compiler lowers its
// classes and enums. Incremental generation under the compile server (haxe_rust-qpam) will lower only the
// modules an edit re-typed and reuse the saved text of the rest. That needs a module's text not to depend
// on which modules were lowered before it in the same request; this test checks that necessary condition.
//
// `-D reflaxe_rust_reverse_module_order` hands Reflaxe the module list in reverse order and reports that
// on stderr. Each fixture below is compiled cold both ways; every generated file must be byte-identical.
// The fixtures cover inheritance, interfaces, generics, enums, reflection, a type-parameter path
// collision, Dynamic in both profiles, and larger programs (24-42 emitted modules) that also write the
// value-struct inference and facade contract reports.
//
// What it does not cover (later qpam steps):
// - Whole-program scans that read `Context.getAllModuleTypes()` directly keep Haxe's order here; a warm
//   server may list modules in another order. They sort their results today; step 8 routes them through
//   one facts interface, where the same reversal can apply.
// - Reversal still lowers every module, so files that collect contributions from all modules (runtime
//   features, consumed Dynamic crossings, the crate root, the source map) always see the full set.
//   Reusing saved modules needs their effects replayed; step 10's `reflaxe_rust_incremental_check`
//   compares that against full generation.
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
    for (const [fixture, hxml] of fixtures) {
      const label = `${fixture}/${hxml}`;
      const caseDir = path.join(scratch, label.replace(/[\/.]/g, "_"));
      const normal = compile(fixture, hxml, path.join(caseDir, "normal"), []);
      assert.doesNotMatch(normal.stderr, reverseNotice, `${label}: the default order must not report a reversal`);
      const reversed = compile(fixture, hxml, path.join(caseDir, "reversed"), ["reflaxe_rust_reverse_module_order"]);
      const notice = reverseNotice.exec(reversed.stderr);
      assert.ok(notice, `${label}: the reversed compile must report the reversal on stderr; got:\n${reversed.stderr}`);
      assert.ok(Number(notice[1]) > 1, `${label}: the reversal must cover more than one module type`);

      const normalFiles = Object.keys(normal.tree).sort();
      assert.deepEqual(Object.keys(reversed.tree).sort(), normalFiles, `${label}: both orders must write the same files`);
      for (const file of normalFiles) {
        assert.ok(reversed.tree[file] === normal.tree[file], `${label}: ${file} differs when modules are lowered in reverse order`);
      }
      fs.rmSync(caseDir, { recursive: true, force: true });
    }
    console.log(`[module-order-independence] OK (${fixtures.length} compilations, both orders)`);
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
