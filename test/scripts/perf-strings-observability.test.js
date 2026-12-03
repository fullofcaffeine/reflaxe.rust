#!/usr/bin/env node
"use strict";

// Contract for the strings benchmark (haxe_rust-j7q4): the handwritten Rust reference written by
// scripts/ci/perf-hxrt-overhead.sh must perform every case and emit the checksum that an independent
// JavaScript replay predicts, both for the whole workload and for each case selected by name. The
// Haxe lanes are checked against the whole-workload bytes by the benchmark itself
// (record_metric_inproc), so all three lanes are held to one observable result.

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync, spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const temporary = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-perf-strings-"));

/**
 * The replay follows the workload description in test/perf/strings/Main.hx, not its code: it never
 * builds the copied records, maps, or joined text, only the lengths each case observes. Every word,
 * name, and address is ASCII, so the character count is the JavaScript string length.
 */
function expectedChecksums() {
  const count = 2_000;
  const mix = (acc, value) => (acc * 33 + value) & 0xffffff;
  const words = Array.from({ length: count }, (_, i) => `w${(i * 7919) % 10007}${i % 3 === 0 ? "-x" : ""}`);
  const names = Array.from({ length: count }, (_, i) => `name-${i}`);
  const emails = Array.from({ length: count }, (_, i) => `user${i}@example.com`);
  const pieceLength = (rounds, pieces, extra) => {
    let acc = 0;
    for (let round = 0; round < rounds; round += 1) {
      let total = 0;
      for (let i = 0; i < pieces; i += 1) total += words[(i + round) % count].length + extra;
      acc = mix(acc, total);
    }
    return acc;
  };
  const pairs = (rounds, separators) => {
    let acc = 0;
    for (let round = 0; round < rounds; round += 1) {
      for (let i = 0; i < count - 1; i += 1) acc = mix(acc, words[i].length + separators + words[i + 1].length);
    }
    return acc;
  };
  const cases = {
    dto_copy: () => {
      let acc = 0;
      for (let round = 0; round < 80; round += 1) {
        acc = mix(acc, count + names[round % count].length + emails[round % count].length + round);
      }
      return acc;
    },
    dto_read: () => {
      let acc = 0;
      for (let round = 0; round < 300; round += 1) {
        for (let i = 0; i < count; i += 1) acc = mix(acc, names[i].length + emails[i].length + round);
      }
      return acc;
    },
    copies: () => {
      let acc = 0;
      for (let round = 0; round < 240; round += 1) {
        for (const word of words) acc = mix(mix(acc, 2 * word.length), word.length + round);
      }
      return acc;
    },
    // Every word is distinct (7919 is invertible modulo the prime 10007), so each count is the round count.
    map: () => words.reduce((acc) => mix(acc, 100), 0),
    concat: () => pairs(120, 1),
    interp: () => pairs(120, 2),
    append: () => pieceLength(160, 400, 0),
    buf: () => pieceLength(160, 400, 1),
    split_join: () => {
      const lineLength = words.slice(0, 200).reduce((total, word) => total + word.length, 0) + 199;
      let acc = 0;
      for (let round = 0; round < 240; round += 1) acc = mix(acc, 200 + lineLength + round);
      return acc;
    },
    threads: () => {
      let sum = 0;
      for (let t = 0; t < 4; t += 1) {
        let local = 0;
        for (let round = 0; round < 80; round += 1) {
          for (let i = 0; i < count; i += 1) local = mix(local, words[(i + t * 7) % count].length + t);
        }
        sum = (sum + local) & 0xffffff;
      }
      return sum;
    },
  };
  const bytes = (value) => {
    const output = Buffer.alloc(4);
    output.writeInt32LE(value);
    return output;
  };
  let all = 0;
  const perCase = {};
  for (const [name, run] of Object.entries(cases)) {
    const value = run();
    all = mix(all, value);
    perCase[name] = bytes(mix(0, value));
  }
  return { all: bytes(all), perCase };
}

try {
  const script = fs.readFileSync(path.join(root, "scripts/ci/perf-hxrt-overhead.sh"), "utf8");
  const fixture = fs.readFileSync(path.join(root, "test/perf/strings/Main.hx"), "utf8");
  const expected = expectedChecksums();
  assert.equal(expected.all.toString("hex"), "b8149500", "the benchmark's expected bytes must equal the replay");
  assert(script.includes('expected_stdout_hex="b8149500"'), "the benchmark checks the Haxe lanes against the replay bytes");
  for (const name of Object.keys(expected.perCase)) {
    assert(fixture.includes(`case "${name}":`), `the Haxe fixture must run the ${name} case`);
  }

  // The writer ends where the particles writers' comment starts; the named boundary fails loudly if the
  // script is reorganized.
  const start = script.indexOf("\nwrite_pure_strings_crate() {");
  const end = script.indexOf("\n# Particles (haxe_rust-jdio)", start);
  assert(start >= 0 && end > start, "find the production writer write_pure_strings_crate");
  const crate = path.join(temporary, "pure_strings");
  execFileSync("bash", ["-s", "--", crate], {
    cwd: root,
    input: `set -eu\n${script.slice(start, end)}\nwrite_pure_strings_crate "$1"\n`,
    stdio: ["pipe", "pipe", "pipe"],
  });
  const binary = path.join(crate, "strings");
  execFileSync("rustc", ["--edition", "2021", "-O", path.join(crate, "src/main.rs"), "-o", binary], {
    stdio: ["ignore", "pipe", "pipe"],
  });
  const run = (args) => {
    const result = spawnSync(binary, args, { maxBuffer: 1024 });
    assert.ifError(result.error);
    assert.equal(result.signal, null, "the reference must not terminate by signal");
    assert.equal(result.status, 0, "the reference must exit successfully");
    return result.stdout;
  };
  assert.deepEqual(run([]), expected.all, "the whole workload must emit the replayed checksum");
  for (const [name, bytes] of Object.entries(expected.perCase)) {
    assert.deepEqual(run([name]), bytes, `case ${name} must emit the replayed checksum`);
  }
  console.log("[perf-strings-observability] OK");
} finally {
  fs.rmSync(temporary, { recursive: true, force: true });
}
