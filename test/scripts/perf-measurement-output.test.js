#!/usr/bin/env node
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const temporary = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-perf-output-"));
const script = fs.readFileSync(path.join(root, "scripts/ci/perf-hxrt-overhead.sh"), "utf8");
const start = script.indexOf("\nmeasure_inprocess_stats_ms() {");
const end = script.indexOf("\nwrite_pure_hello_crate() {", start);
assert(start >= 0 && end > start, "find the production batch measurement function");

function measure(body, expectedHex = "c10a3700") {
  const binary = path.join(temporary, "fixture");
  const output = path.join(temporary, "timing.tsv");
  fs.writeFileSync(binary, `#!/bin/sh\n${body}\n`, { mode: 0o700 });
  return spawnSync("bash", ["-s", "--", binary, output, expectedHex, root], {
    cwd: root,
    encoding: "utf8",
    input: `set -eu\nroot_dir="$4"\n${script.slice(start, end)}\nmeasure_inprocess_stats_ms "$1" 2 "$2" "$3"\n`,
  });
}

try {
  const valid = measure("printf '\\301\\012\\067\\000'");
  assert.ifError(valid.error);
  assert.equal(valid.status, 0, valid.stderr);
  assert.match(valid.stdout.trim(), /^\d+\.\d+\t\d+\.\d+\t\d+\.\d+\t\d+\.\d+$/);
  for (const [label, body] of [
    ["missing output", "exit 0"],
    ["wrong checksum", "printf 'xxxx'"],
    ["truncated checksum", "printf '\\301\\012\\067'"],
    ["extra output", "printf '\\301\\012\\067\\000extra'"],
    ["failed process", "printf '\\301\\012\\067\\000'; exit 7"],
    ["later missing sample", "if [ -f \"$0.once\" ]; then exit 0; fi\ntouch \"$0.once\"\nprintf '\\301\\012\\067\\000'"],
    ["terminated process", "kill -TERM $$"],
  ]) {
    const result = measure(body);
    assert.ifError(result.error);
    assert.notEqual(result.status, 0, `${label} must not produce accepted timing evidence`);
  }
  assert.notEqual(measure("exit 0", "not-hex").status, 0, "malformed expected checksum must fail");
  assert.equal(measure("exit 0", "").status, 0, "unmodified benchmark families keep their existing output policy");
  console.log("[perf-measurement-output] OK");
} finally {
  fs.rmSync(temporary, { recursive: true, force: true });
}
