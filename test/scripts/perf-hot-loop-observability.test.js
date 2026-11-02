#!/usr/bin/env node
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync, spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const temporary = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-perf-contract-"));

/**
 * Compute the expected checksum independently of the repeated Rust/Haxe loop.
 * Each crunch adds the same index-dependent sequence modulo 2^31. Summing that
 * sequence once, then multiplying by the batch count, gives an independent
 * oracle without reproducing the benchmark's nested state transitions.
 */
function expectedChecksum() {
  const modulus = 2n ** 31n;
  function incrementSum(count) {
    // For these workload sizes every term is below 2^31 and the sum is below
    // 2^53, so this Number addition is exact before conversion to BigInt.
    let sum = 0;
    for (let index = 0; index < count; index += 1) {
      sum += (index * 31) ^ Math.floor(index / 8);
    }
    assert(Number.isSafeInteger(sum));
    return BigInt(sum);
  }
  const batches = 24n;
  const checksum = (0x2badn + incrementSum(1024)
    + batches * incrementSum(4_000_000)
    + batches * (batches - 1n) / 2n) % modulus;
  const output = Buffer.alloc(4);
  output.writeUInt32LE(Number(checksum));
  return output;
}

try {
  // Exercise the production benchmark's writer without starting the complete
  // benchmark suite. The two named function boundaries deliberately fail if
  // the script is reorganized, rather than silently testing a copied baseline.
  const script = fs.readFileSync(path.join(root, "scripts/ci/perf-hxrt-overhead.sh"), "utf8");
  const start = script.indexOf("\nwrite_pure_hot_loop_inproc_crate() {");
  const end = script.indexOf("\nwrite_pure_bytes_crate() {", start);
  assert(start >= 0 && end > start, "find the production hot-loop crate writer");
  execFileSync("bash", ["-s", "--", temporary, root], {
    cwd: root,
    input: `set -eu\nroot_dir="$2"\n${script.slice(start, end)}\nwrite_pure_hot_loop_inproc_crate "$1"\n`,
    stdio: ["pipe", "pipe", "pipe"],
  });
  const binary = path.join(temporary, "hot-loop");
  execFileSync("rustc", ["--edition", "2021", "-O", path.join(temporary, "src/main.rs"), "-o", binary], {
    stdio: ["ignore", "pipe", "pipe"],
  });
  const result = spawnSync(binary, [], { maxBuffer: 1024 });
  assert.ifError(result.error);
  assert.equal(result.signal, null, "optimized baseline must not terminate by signal");
  assert.equal(result.status, 0, "optimized baseline must exit successfully");
  assert.deepEqual(result.stdout, expectedChecksum(),
    "optimized hot-loop baseline must emit the exact independently checked checksum");
  console.log("[perf-hot-loop-observability] OK");
} finally {
  fs.rmSync(temporary, { recursive: true, force: true });
}
