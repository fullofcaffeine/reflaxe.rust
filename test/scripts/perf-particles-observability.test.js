#!/usr/bin/env node
"use strict";

// Contract for the particles benchmark (haxe_rust-jdio): both handwritten Rust references written by
// scripts/ci/perf-hxrt-overhead.sh must perform the workload and emit the checksum that an
// independently derived oracle predicts. The Haxe lanes are checked against the same bytes by the
// benchmark itself (record_metric_inproc), so all four lanes are held to one observable result.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync, spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const temporary = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-perf-particles-"));

/**
 * The oracle does not replay the simulation. After `steps` steps of `pos += vel * dt`, particle i
 * sits at `pos0(i) + steps * dt * vel(i)`, so the coordinate sum is the closed form below:
 * pos0 contributes 0.75 * i, and vel contributes 1.5 + 0.01 * (i % 7) - 0.01 * (i % 5).
 * Floating-point rounding over 10 million additions stays far below the 0.4 margin to the next
 * integer, so truncation gives the same checksum the program computes.
 */
function expectedChecksum() {
  const count = 10_000;
  const steps = 1_000;
  const dt = 0.01;
  let mod7 = 0;
  let mod5 = 0;
  for (let i = 0; i < count; i += 1) {
    mod7 += i % 7;
    mod5 += i % 5;
  }
  const positions = 0.75 * (count * (count - 1)) / 2;
  const velocities = 1.5 * count + 0.01 * mod7 - 0.01 * mod5;
  const sum = positions + steps * dt * velocities;
  assert(Math.abs(sum - Math.round(sum)) > 0.1, "the oracle needs a safe margin from an integer boundary");
  const output = Buffer.alloc(4);
  output.writeInt32LE(Math.trunc(sum));
  return output;
}

function writerSource(script, name, nextName) {
  const start = script.indexOf(`\n${name}() {`);
  const end = script.indexOf(`\n${nextName}() {`, start);
  assert(start >= 0 && end > start, `find the production writer ${name}`);
  return script.slice(start, end);
}

try {
  const script = fs.readFileSync(path.join(root, "scripts/ci/perf-hxrt-overhead.sh"), "utf8");
  const expected = expectedChecksum();
  assert.equal(expected.toString("hex"), "91733e02", "the benchmark's expected bytes must equal the oracle");
  assert(script.includes('expected_stdout_hex="91733e02"'), "the benchmark checks the Haxe lanes against the oracle bytes");
  // Each writer ends where the next top-level definition starts; the second writer is followed by the
  // option parsing. The named boundaries fail loudly if the script is reorganized.
  const writers = [
    { name: "write_pure_particles_crate", source: writerSource(script, "write_pure_particles_crate", "write_pure_particles_rc_crate") },
    { name: "write_pure_particles_rc_crate", source: (() => {
      const start = script.indexOf("\nwrite_pure_particles_rc_crate() {");
      const end = script.indexOf("\nupdate_baseline=0\n", start);
      assert(start >= 0 && end > start, "find the production writer write_pure_particles_rc_crate");
      return script.slice(start, end);
    })() },
  ];
  for (const writer of writers) {
    const source = writer.source;
    const crate = path.join(temporary, writer.name);
    execFileSync("bash", ["-s", "--", crate], {
      cwd: root,
      input: `set -eu\n${source}\n${writer.name} "$1"\n`,
      stdio: ["pipe", "pipe", "pipe"],
    });
    const binary = path.join(crate, "particles");
    execFileSync("rustc", ["--edition", "2021", "-O", path.join(crate, "src/main.rs"), "-o", binary], {
      stdio: ["ignore", "pipe", "pipe"],
    });
    const result = spawnSync(binary, [], { maxBuffer: 1024 });
    assert.ifError(result.error);
    assert.equal(result.signal, null, `${writer.name} must not terminate by signal`);
    assert.equal(result.status, 0, `${writer.name} must exit successfully`);
    assert.deepEqual(result.stdout, expected, `${writer.name} must emit the independently derived checksum`);
  }
  console.log("[perf-particles-observability] OK");
} finally {
  fs.rmSync(temporary, { recursive: true, force: true });
}
