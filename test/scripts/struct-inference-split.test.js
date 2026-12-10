#!/usr/bin/env node
"use strict";

// Value-struct inference walked class by class (step 9b-2 of docs/incremental-generation.md).
//
// The body walk of value-struct inference runs once per user class, each time against the
// inference state as it stood after the signature walks. The rejections each class's walk makes are
// then replayed in class order. This test checks that the split gives the same result as one walk
// over every class:
// 1. `test/contract/struct_inference_split` uses each candidate from two classes in different
//    modules. With `-D reflaxe_rust_startup_split_check` (test only) the compiler also runs the
//    earlier single walk and stops with an internal compiler error when the rejections differ. The
//    compile must pass, and `value_struct_inference.txt` must hold the pinned decisions: a reason
//    from the first class walked wins over a later class's reason, an index write in one module is
//    rejected by a `pop` in another, a constant `Reflect.field` on another module's class rejects the
//    field's class, and a class lookup by a computed name rejects every candidate still open.
// 2. The same decisions with the module types lowered in reverse order
//    (`-D reflaxe_rust_reverse_module_order`), and with a late rejection forced on the accepted class
//    (`-D reflaxe_rust_force_late_struct_rejection`).
// 3. `-D reflaxe_rust_startup_split_check=fault` drops the split walk's last rejection, and the
//    compile must then fail with the internal compiler error, so the comparison is not empty.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const fixture = path.join(root, "test", "contract", "struct_inference_split");
const reportName = "value_struct_inference.txt";
const reverseNotice = /^reflaxe_rust_reverse_module_order: lowering \d+ module types in reverse order$/m;
const splitError = "value-struct inference walked class by class differs from the whole walk";

const identity = "`==` and `!=` compare Haxe class instances by identity, which a `@:rustStruct` value does not have; compare its fields instead";
const mainReport = [
  "accepted|shapes.Money|shapes/Money.hx:3|emitted=true",
  "rejected|shapes.Cell|use|a/Alpha.hx:14|a write by index is safe only while no array of `Cell` can shrink, but one is shortened on line 14 (`pop`, `shift`, or `splice`)",
  `rejected|shapes.Point|use|a/Alpha.hx:9|${identity}`,
  "rejected|shapes.Stamp|use|b/Beta.hx:18|`Reflect.field` with the constant name \"stamp\" stores the field value as Dynamic", // dynamic-usage-guard: allow Expected diagnostic text.
  "rejected|shapes.Tag|use|b/Beta.hx:18|a `@:rustStruct` value cannot be stored as `Dynamic`: Dynamic, Any, anonymous, and generic slots need class identity", // dynamic-usage-guard: allow Expected diagnostic text.
];
const computed = "`Type.resolveClass` with a name computed at run time can find any class";
const reflectReport = [
  `rejected|shapes.Cell|computed-reflection-name|c/Gamma.hx:5|${computed}`,
  `rejected|shapes.Money|computed-reflection-name|c/Gamma.hx:5|${computed}`,
  `rejected|shapes.Point|use|a/Alpha.hx:9|${identity}`,
];
const lateReport = [
  mainReport[1],
  "rejected|shapes.Money|use|shapes/Money.hx:3|a value holding `Money` is stored as Dynamic", // dynamic-usage-guard: allow Expected diagnostic text.
  ...mainReport.slice(2),
];

const scratch = fs.mkdtempSync(path.join(os.tmpdir(), "struct-inference-split-"));

function compile(label, hxml, defines) {
  const out = path.join(scratch, label);
  const args = [hxml, "-D", `rust_output=${out}`, ...defines.flatMap((define) => ["-D", define])];
  const result = spawnSync(haxe, args, { cwd: fixture, encoding: "utf8", timeout: 300_000 });
  const report = path.join(out, reportName);
  return {
    status: result.status,
    output: `${result.stdout || ""}${result.stderr || ""}${result.error ? String(result.error) : ""}`,
    report: fs.existsSync(report) ? fs.readFileSync(report, "utf8").trim().split("\n") : null,
  };
}

function expectReport(label, hxml, defines, expected) {
  const result = compile(label, hxml, ["reflaxe_rust_startup_split_check", ...defines]);
  assert.equal(result.status, 0, `${label}: compile failed:\n${result.output}`);
  assert.deepEqual(result.report, expected, `${label}: ${reportName} differs`);
  return result;
}

try {
  expectReport("main", "compile.hxml", [], mainReport);
  const reversed = expectReport("main-reversed", "compile.hxml", ["reflaxe_rust_reverse_module_order"], mainReport);
  assert.match(reversed.output, reverseNotice, "main-reversed: the module types were not lowered in reverse order");
  expectReport("reflect", "compile.reflect.hxml", [], reflectReport);
  expectReport("late", "compile.hxml", ["reflaxe_rust_force_late_struct_rejection=shapes.Money"], lateReport);

  const fault = compile("fault", "compile.hxml", ["reflaxe_rust_startup_split_check=fault"]);
  assert.notEqual(fault.status, 0, "fault: the compile passed, so the split check compared nothing");
  assert.ok(fault.output.includes(splitError), `fault: no split-check error in:\n${fault.output}`);

  console.log("[struct-inference-split] OK (2 programs, 4 checked compiles, the check fails when a rejection is dropped)");
} finally {
  fs.rmSync(scratch, { recursive: true, force: true });
}
