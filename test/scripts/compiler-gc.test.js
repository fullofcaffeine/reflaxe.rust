#!/usr/bin/env node
"use strict";

// Contract (haxe_rust-96se): the compiler raises the Haxe process's garbage-collector settings to a
// 4M-word minor heap and `space_overhead` 200 before typing, never lowers larger values (for example from
// OCAMLRUNPARAM), leaves them alone with `-D reflaxe_rust_gc=off`, sets exact values with
// `-D reflaxe_rust_gc=<words>,<overhead>`, and rejects any other value. The `reflaxe_rust_phase_times`
// report names the settings in effect, which is what this test reads.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const haxe = path.join(root, "node_modules", ".bin", process.platform === "win32" ? "haxe.cmd" : "haxe");
const work = fs.mkdtempSync(path.join(os.tmpdir(), "reflaxe-rust-gc-"));

function compile(label, defines, extraEnv) {
  const report = path.join(work, `${label}-times.txt`);
  const env = { ...process.env, ...extraEnv };
  // OCaml reads CAMLRUNPARAM when OCAMLRUNPARAM is absent.
  if (!extraEnv || !("OCAMLRUNPARAM" in extraEnv)) delete env.OCAMLRUNPARAM;
  delete env.CAMLRUNPARAM;
  const args = [
    "-cp", path.join(root, "examples", "hello"),
    "-lib", "reflaxe.rust",
    "-D", "reflaxe_rust_profile=portable",
    "-D", `rust_output=${path.join(work, `${label}-out`)}`,
    "-D", "rust_no_build",
    "-D", `reflaxe_rust_phase_times=${report}`,
    "-main", "Main",
    ...defines.flatMap((define) => ["-D", define]),
  ];
  const result = spawnSync(haxe, args, { cwd: root, env, encoding: "utf8", timeout: 300_000 });
  const output = `${result.stdout || ""}${result.stderr || ""}`;
  const line = fs.existsSync(report)
    ? (fs.readFileSync(report, "utf8").split("\n").find((text) => text.includes("garbage collector:")) || "")
    : "";
  const match = /minor heap (\d+) words, space overhead (\d+)/.exec(line);
  return {
    status: result.status,
    output,
    settings: match ? { minorHeapWords: Number(match[1]), spaceOverhead: Number(match[2]) } : null,
  };
}

function expectSettings(label, result, expected) {
  assert.equal(result.status, 0, `${label}: compile failed\n${result.output}`);
  assert.ok(result.settings, `${label}: the phase-times report has no garbage-collector line`);
  assert.deepEqual(result.settings, expected, `${label}: garbage-collector settings`);
}

try {
  const tuned = compile("default", [], undefined);
  expectSettings("default", tuned, { minorHeapWords: 4 * 1024 * 1024, spaceOverhead: 200 });

  const larger = compile("larger", [], { OCAMLRUNPARAM: "s=8M,o=300" });
  expectSettings("OCAMLRUNPARAM larger than the defaults", larger, { minorHeapWords: 8 * 1024 * 1024, spaceOverhead: 300 });

  const off = compile("off", ["reflaxe_rust_gc=off"], undefined);
  assert.equal(off.status, 0, `off: compile failed\n${off.output}`);
  assert.ok(off.settings, "off: the phase-times report has no garbage-collector line");
  assert.ok(off.settings.minorHeapWords < 4 * 1024 * 1024, `off: minor heap was raised (${off.settings.minorHeapWords} words)`);
  assert.ok(off.settings.spaceOverhead < 200, `off: space overhead was raised (${off.settings.spaceOverhead})`);

  const exact = compile("exact", ["reflaxe_rust_gc=1048576,150"], { OCAMLRUNPARAM: "s=8M,o=300" });
  expectSettings("exact values", exact, { minorHeapWords: 1048576, spaceOverhead: 150 });

  for (const value of ["fast", "4M,200", "4194304,99999999"]) {
    const invalid = compile("invalid", [`reflaxe_rust_gc=${value}`], undefined);
    assert.notEqual(invalid.status, 0, `invalid \`${value}\`: a mistyped or out-of-range value must stop the compile`);
    assert.ok(
      invalid.output.includes(`reflaxe_rust_gc expects \`off\` or \`<minor heap words>,<space overhead>\` (got \`${value}\`)`),
      `invalid \`${value}\`: missing error\n${invalid.output}`,
    );
  }

  console.log(
    `[compiler-gc] OK (defaults raised to 4M words and 200; OCAMLRUNPARAM's larger values kept; off leaves `
      + `${off.settings.minorHeapWords} words and ${off.settings.spaceOverhead}; exact values set; mistyped and out-of-range values are rejected)`,
  );
} finally {
  fs.rmSync(work, { recursive: true, force: true });
}
