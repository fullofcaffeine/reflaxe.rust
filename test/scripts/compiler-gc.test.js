#!/usr/bin/env node
"use strict";

// The collector belongs to the entire Haxe process, including other projects on a shared server.
// Read the phase report in fresh processes to check that only explicit requests change the settings.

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
  // Use known, non-default settings so silently resetting to OCaml's defaults also fails.
  const small = { OCAMLRUNPARAM: "s=512k,o=135" };
  const original = { minorHeapWords: 512 * 1024, spaceOverhead: 135 };
  expectSettings("no define", compile("default", [], small), original);
  expectSettings("off", compile("off", ["reflaxe_rust_gc=off"], small), original);

  const tuned = compile("tuned", ["reflaxe_rust_gc"], small);
  expectSettings("opt-in", tuned, { minorHeapWords: 4 * 1024 * 1024, spaceOverhead: 200 });

  const larger = compile("larger", ["reflaxe_rust_gc"], { OCAMLRUNPARAM: "s=8M,o=300" });
  expectSettings("larger values kept", larger, { minorHeapWords: 8 * 1024 * 1024, spaceOverhead: 300 });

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
    "[compiler-gc] OK (no define and off preserve settings, opt-in raises only smaller values, exact and invalid values checked)",
  );
} finally {
  fs.rmSync(work, { recursive: true, force: true });
}
