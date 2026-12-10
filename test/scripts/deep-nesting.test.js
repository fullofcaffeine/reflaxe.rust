#!/usr/bin/env node
"use strict";
// Contract (haxe_rust-f7dp): deeply nested expressions compile under the library's own configuration.
//
// The compiler walks typed expressions recursively, about ten interpreter frames per level of nesting.
// Haxe's macro interpreter stops at 1,000 frames unless `-D eval-call-stack-depth` raises it, so a body
// with about 300 levels of nesting (a long string concatenation, a chain of `?:`) stopped the compile with
// "Uncaught exception Stack overflow". The library's hxml files raise the limit. This test generates one
// body with a 1,000-term concatenation (about 10,000 frames) and 500 nested `?:` and compiles it with
// `-lib reflaxe.rust` in both profiles, through Haxe directly (not a compile server, whose interpreter
// keeps the limit of the request that created it). 3,000 and 10,000 levels were checked by hand; 500
// nested `?:` stays within rustc's own parser limit for nested `if`/`else`, so the output also builds.
// It also checks that the packaged extraParams.hxml carries the same define as the source-checkout hxml.
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const terms = 1000;
const conditions = 500;
const define = "-D eval-call-stack-depth=100000";
const compileTimeoutMs = 600_000;

function program() {
  const parts = [];
  for (let i = 0; i < terms; i += 1) parts.push(i % 2 === 0 ? "x" : `"${i % 10}"`);
  let nested = "0";
  for (let i = 0; i < conditions; i += 1) nested = `(x > ${i} ? ${i} : ${nested})`;
  return "class Main {\n\tstatic function main():Void {\n\t\tvar x = Std.random(10);\n"
    + `\t\tvar text:String = "" + ${parts.join(" + ")};\n`
    + `\t\tvar picked:Int = ${nested};\n`
    + "\t\ttrace(text.length + picked);\n\t}\n}\n";
}

for (const config of ["haxe_libraries/reflaxe.rust.hxml", "extraParams.hxml"]) {
  const lines = fs.readFileSync(path.join(root, config), "utf8").split("\n").map((line) => line.trim());
  assert.ok(lines.includes(define), `${config} must contain \`${define}\``);
}

const work = fs.mkdtempSync(path.join(os.tmpdir(), "reflaxe-rust-deep-nesting-"));
try {
  const source = path.join(work, "src");
  fs.mkdirSync(source);
  fs.writeFileSync(path.join(source, "Main.hx"), program());
  for (const profile of ["portable", "metal"]) {
    const started = Date.now();
    const result = spawnSync(haxe, [
      "-cp", source,
      "-lib", "reflaxe.rust",
      "-D", `reflaxe_rust_profile=${profile}`,
      "-D", "rust_codegen_only",
      "-D", `rust_output=${path.join(work, `out-${profile}`)}`,
      "-main", "Main",
    ], { cwd: root, encoding: "utf8", timeout: compileTimeoutMs });
    if (result.error && result.error.code === "ETIMEDOUT")
      assert.fail(`${profile}: the compile did not finish within ${compileTimeoutMs / 1000} seconds`);
    assert.ifError(result.error);
    const output = `${result.stdout}${result.stderr}`;
    assert.equal(result.status, 0, `${profile}: the deeply nested body must compile\n${output.slice(0, 2000)}`);
    const main = fs.readFileSync(path.join(work, `out-${profile}`, "src", "main.rs"), "utf8");
    assert.ok(main.includes(`${conditions - 1}`), `${profile}: the generated main does not contain the innermost branch`);
    console.log(`[deep-nesting] ${profile}: compiled in ${((Date.now() - started) / 1000).toFixed(1)} s`);
  }
  console.log(`[deep-nesting] OK (${terms}-term concatenation and ${conditions} nested ?: compile in portable and metal; both hxml files set the limit)`);
} finally {
  fs.rmSync(work, { recursive: true, force: true });
}
