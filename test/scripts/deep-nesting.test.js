#!/usr/bin/env node
"use strict";
// Contract (haxe_rust-f7dp): deeply nested expressions compile under the library's own configuration.
//
// The compiler walks typed expressions recursively, about ten interpreter frames per level of nesting.
// Haxe's macro interpreter stops at 1,000 frames unless `-D eval-call-stack-depth` raises it, so a body
// with about 300 levels of nesting (a long string concatenation, a chain of `?:`) stopped the compile with
// "Uncaught exception Stack overflow". The library's hxml files raise the limit. This test generates one
// body with a 3,000-term concatenation and 3,000 nested `?:` and compiles it with `-lib reflaxe.rust` in
// both profiles, through Haxe directly (not a compile server, whose interpreter keeps the limit of the
// request that created it).
const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const levels = 3000;
const compileTimeoutMs = 600_000;

function program() {
  const terms = [];
  for (let i = 0; i < levels; i += 1) terms.push(i % 2 === 0 ? "x" : `"${i % 10}"`);
  let nested = "0";
  for (let i = 0; i < levels; i += 1) nested = `(x > ${i} ? ${i} : ${nested})`;
  return "class Main {\n\tstatic function main():Void {\n\t\tvar x = Std.random(10);\n"
    + `\t\tvar text:String = "" + ${terms.join(" + ")};\n`
    + `\t\tvar picked:Int = ${nested};\n`
    + "\t\ttrace(text.length + picked);\n\t}\n}\n";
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
    assert.equal(result.status, 0, `${profile}: ${levels} levels of nesting must compile\n${output.slice(0, 2000)}`);
    const main = fs.readFileSync(path.join(work, `out-${profile}`, "src", "main.rs"), "utf8");
    assert.ok(main.includes(`${levels - 1}`), `${profile}: the generated main does not contain the innermost branch`);
    console.log(`[deep-nesting] ${profile}: ${levels} levels compiled in ${((Date.now() - started) / 1000).toFixed(1)} s`);
  }
  console.log(`[deep-nesting] OK (${levels}-term concatenation and ${levels} nested ?: compile in portable and metal)`);
} finally {
  fs.rmSync(work, { recursive: true, force: true });
}
