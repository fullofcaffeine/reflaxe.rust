#!/usr/bin/env node
"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const os = require("node:os");
const path = require("node:path");
const { execFileSync } = require("node:child_process");

const root = path.resolve(__dirname, "../..");
const temporary = fs.mkdtempSync(path.join(os.tmpdir(), "hxrust-perf-protocol-"));
const script = fs.readFileSync(path.join(root, "scripts/ci/perf-hxrt-overhead.sh"), "utf8");
const marker = "node <<'NODE'\n";
const start = script.lastIndexOf(marker) + marker.length;
const end = script.indexOf("\nNODE\n", start);
assert(start >= marker.length && end > start, "find the production report emitter");

// These synthetic metrics exercise report decisions only. They are not timing
// evidence. Every family is present so the real emitter validates its full input.
const columns = ["id", "case", "profile", "kind", "binary_bytes", "stripped_bytes",
  "runtime_mode", "runtime_metric_ms", "runtime_mean_ms", "runtime_median_ms",
  "runtime_mad_ms", "runtime_iterations"];
const metrics = [columns.join("\t")];
for (const family of ["hello", "array", "hot_loop", "hot_loop_inproc", "hot_loop_no_hxrt",
  "bytes", "json", "json_schema_validate", "int64", "particles", "strings", "chat"]) {
  const profiles = family === "hot_loop_no_hxrt" ? ["metal", "pure"]
    : family === "chat" ? ["portable", "metal"] : ["portable", "metal", "pure"];
  for (const profile of profiles) {
    const id = profile === "pure" ? `${family}_pure_rust` : `${family}_haxe_${profile}`;
    metrics.push([id, family, profile, profile === "pure" ? "pure_rust" : "haxe",
      100000, 90000, "inproc", 10, 10, 10, 0, 80].join("\t"));
  }
}
// The particles family also has an ordinary-class Haxe lane per profile and a second handwritten
// reference, the Rc<RefCell> object model.
for (const profile of ["portable", "metal"]) {
  metrics.push([`particles_class_haxe_${profile}`, "particles", profile, "haxe",
    100000, 90000, "inproc", 10, 10, 10, 0, 80].join("\t"));
}
metrics.push(["particles_pure_rust_rc", "particles", "pure_rc", "pure_rust",
  100000, 90000, "inproc", 10, 10, 10, 0, 80].join("\t"));
fs.writeFileSync(path.join(temporary, "metrics.tsv"), `${metrics.join("\n")}\n`);
const historical = JSON.parse(fs.readFileSync(path.join(root, "scripts/ci/perf/hxrt-baseline.json"), "utf8"));
delete historical.protocol;

function emit(baseline, mode, update = false) {
  fs.writeFileSync(path.join(temporary, "baseline.json"), JSON.stringify(baseline));
  const env = { ...process.env };
  for (const key of Object.keys(env)) {
    if (key.startsWith("HXRT_PERF_")) delete env[key];
  }
  for (const [key, file] of Object.entries({
    METRICS_TSV: "metrics.tsv", CURRENT_JSON: "current.json", COMPARISON_JSON: "comparison.json",
    SUMMARY_MD: "summary.md", WARNINGS_TXT: "warnings.txt", FAILURES_TXT: "failures.txt",
    BASELINE_FILE: "baseline.json",
  })) env[`HXRT_PERF_${key}`] = path.join(temporary, file);
  env.HXRT_PERF_GATE_MODE = mode;
  env.HXRT_PERF_UPDATE_BASELINE = update ? "1" : "0";
  // Freeze only the report timestamp to test byte-for-byte deterministic output.
  const clock = 'global.Date = class extends Date { constructor(...args) { super(...(args.length ? args : ["2026-11-01T00:00:00Z"])); } };\n';
  execFileSync(process.execPath, ["-"], { input: clock + script.slice(start, end), env, stdio: ["pipe", "pipe", "pipe"] });
  return {
    current: JSON.parse(fs.readFileSync(path.join(temporary, "current.json"))),
    comparison: JSON.parse(fs.readFileSync(path.join(temporary, "comparison.json"))),
    baseline: JSON.parse(fs.readFileSync(path.join(temporary, "baseline.json"))),
    artifacts: ["current.json", "comparison.json", "summary.md", "warnings.txt", "failures.txt"]
      .map(file => fs.readFileSync(path.join(temporary, file), "utf8")),
  };
}

try {
  for (const mode of ["pr", "nightly"]) {
    const old = emit(historical, mode);
    assert(old.comparison.failures.some(failure => failure.includes("hot_loop_protocol_mismatch")),
      `${mode} must reject the historical unobservable workload`);
    assert.equal(old.comparison.hotLoopBaselineCompatible, false);
  }
  const soft = emit(historical, "soft");
  assert(soft.comparison.warnings.some(warning => warning.includes("hot_loop_protocol_mismatch")));
  assert.equal(soft.comparison.failureCount, 0, "soft mode remains warning-only");
  const generated = emit(historical, "soft", true);
  assert.equal(generated.baseline.protocol.hotLoopWorkload, generated.current.protocol.hotLoopWorkload);
  assert.equal(generated.current.protocol.inprocTimingScope, "whole_process_including_startup_and_output");
  const matching = emit(generated.baseline, "pr");
  assert.equal(matching.comparison.hotLoopBaselineCompatible, true);
  assert.equal(matching.comparison.failureCount, 0);
  assert.deepEqual(matching.artifacts, emit(generated.baseline, "pr").artifacts,
    "identical inputs and timestamp must produce identical report artifacts");
  for (const scope of [undefined, "arithmetic_kernel_only"]) {
    const otherScope = structuredClone(generated.baseline);
    if (scope === undefined) delete otherScope.protocol.inprocTimingScope;
    else otherScope.protocol.inprocTimingScope = scope;
    for (const mode of ["pr", "nightly", "soft"]) {
      const result = emit(otherScope, mode);
      assert.equal(result.comparison.hotLoopBaselineCompatible, false,
        `${mode} must reject a missing or different timing boundary`);
      assert(result.comparison.warnings.some(message => message.includes("hot_loop_protocol_mismatch")));
      assert.equal(result.comparison.failures.some(message => message.includes("hot_loop_protocol_mismatch")),
        mode !== "soft", "timing mismatch follows the selected gate policy");
    }
  }
  const future = structuredClone(generated.baseline);
  future.protocol.hotLoopWorkload = "unknown-future-protocol";
  future.derivedBaseline.hotLoopInprocOverheadRatios.metal.runtimeRatio = 0.001;
  future.derivedBaseline.hotLoopNoHxrtOverheadRatios.metal.binaryRatio = 0.001;
  future.derivedBaseline.helloOverheadRatios.portable.binaryRatio = 0.001;
  const incompatible = emit(future, "pr");
  assert(incompatible.comparison.failures.some(failure => failure.includes("hot_loop_protocol_mismatch")));
  assert(![...incompatible.comparison.failures, ...incompatible.comparison.warnings]
    .some(message => /^hot_loop_(inproc|no_hxrt)_overhead\./.test(message)),
    "incompatible hot-loop values must not produce misleading regression comparisons");
  assert(incompatible.comparison.failures.some(failure => failure.startsWith("hello_overhead.")),
    "an incompatible hot-loop protocol must not bypass other families");
  const regression = structuredClone(generated.baseline);
  regression.derivedBaseline.hotLoopInprocOverheadRatios.metal.runtimeRatio = 0.1;
  assert(emit(regression, "pr").comparison.failures.some(failure => failure.startsWith("hot_loop_inproc_overhead.")),
    "matching protocols must still enforce the existing regression budget");
  console.log("[perf-baseline-protocol] OK");
} finally {
  fs.rmSync(temporary, { recursive: true, force: true });
}
