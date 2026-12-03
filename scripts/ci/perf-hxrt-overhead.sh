#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
invocation_dir="$(pwd)"
cd "$root_dir"

usage() {
  cat <<'USAGE'
Usage:
  bash scripts/ci/perf-hxrt-overhead.sh [options]

Options:
  --update-baseline         Regenerate scripts/ci/perf/hxrt-baseline.json from current metrics.
  --gate-mode <mode>        Gate mode: soft|pr|nightly (default: soft, or $HXRT_PERF_GATE_MODE).
  --keep-work               Keep build work directory under .cache/perf-hxrt/work.
  -h, --help                Show this help.

Environment:
  HAXE_BIN                  Haxe binary (default: haxe)
  CARGO_BIN                 Cargo binary (default: cargo)
  HXRT_PERF_CACHE_DIR       Cache/output root (default: .cache/perf-hxrt)
  HXRT_PERF_BASELINE_FILE   Baseline JSON path (default: scripts/ci/perf/hxrt-baseline.json)
  HXRT_PERF_SIZE_WARN_PCT   Soft warning threshold for size ratios (default: 5)
  HXRT_PERF_RUNTIME_WARN_PCT Soft warning threshold for runtime ratios (default: 10)
  HXRT_PERF_HELLO_ITERS     Startup loop count for hello case (default: 300)
  HXRT_PERF_ARRAY_ITERS     Startup loop count for array case (default: 300)
  HXRT_PERF_HOT_LOOP_ITERS  Startup loop count for hot_loop case (default: 300)
  HXRT_PERF_HOT_LOOP_INPROC_RUNS Process-batch sample count for hot_loop_inproc binaries (default: 80)
  HXRT_PERF_HOT_LOOP_NO_HXRT_INPROC_RUNS Process-batch sample count for hot_loop_no_hxrt binaries (default: 20)
  HXRT_PERF_BYTES_INPROC_RUNS Process-batch sample count for bytes microbench binaries (default: 60)
  HXRT_PERF_JSON_INPROC_RUNS Process-batch sample count for json and json_schema_validate binaries (default: 60)
  HXRT_PERF_INT64_INPROC_RUNS Process-batch sample count for int64 microbench binaries (default: 20)
  HXRT_PERF_PARTICLES_INPROC_RUNS Process-batch sample count for particles binaries (default: 15)
  HXRT_PERF_STRINGS_INPROC_RUNS Process-batch sample count for strings binaries (default: 15)
  HXRT_PERF_CHAT_ITERS      Startup loop count for chat headless case (default: 40)
  HXRT_PERF_PORTABLE_METAL_ARRAY_MAX
                            Runtime ratio budget for portable-vs-metal array convergence (default: 1.08)
  HXRT_PERF_PORTABLE_METAL_HOT_LOOP_INPROC_MAX
                            Runtime ratio budget for portable-vs-metal hot_loop_inproc convergence (default: 1.05)
  HXRT_PERF_PORTABLE_METAL_BYTES_MAX
                            Runtime ratio budget for portable-vs-metal bytes convergence (default: 1.08)
  HXRT_PERF_PORTABLE_METAL_JSON_MAX
                            Runtime ratio budget for portable-vs-metal json convergence (default: 1.12)
  HXRT_PERF_PORTABLE_METAL_INT64_MAX
                            Runtime ratio budget for portable-vs-metal int64 convergence (default: 1.08)
  HXRT_PERF_GATE_MODE       Gate mode: soft|pr|nightly (default: soft).
  HXRT_PERF_PR_SIZE_FAIL_PCT
                            PR hard-fail size regression threshold vs baseline (default: 20)
  HXRT_PERF_PR_RUNTIME_FAIL_PCT
                            PR hard-fail runtime regression threshold vs baseline (default: 25)
  HXRT_PERF_PR_PORTABLE_METAL_ARRAY_MAX
                            PR hard-fail portable/metal array runtime convergence max ratio (default: 1.20)
  HXRT_PERF_PR_PORTABLE_METAL_HOT_LOOP_INPROC_MAX
                            PR hard-fail portable/metal hot_loop_inproc runtime convergence max ratio (default: 1.10)
  HXRT_PERF_PR_PORTABLE_METAL_BYTES_MAX
                            PR warning target for portable/metal bytes runtime convergence ratio (default: 1.20)
  HXRT_PERF_PR_PORTABLE_METAL_JSON_MAX
                            PR hard-fail portable/metal json-family runtime convergence max ratio (default: 1.25)
  HXRT_PERF_PR_PORTABLE_METAL_INT64_MAX
                            PR hard-fail portable/metal int64 runtime convergence max ratio (default: 1.20)
  HXRT_PERF_NIGHTLY_SIZE_FAIL_PCT
                            Nightly hard-fail size regression threshold vs baseline (default: 8)
  HXRT_PERF_NIGHTLY_RUNTIME_FAIL_PCT
                            Nightly hard-fail runtime regression threshold vs baseline (default: 15)
  HXRT_PERF_NIGHTLY_PORTABLE_METAL_ARRAY_MAX
                            Nightly hard-fail portable/metal array runtime convergence max ratio (default: 1.08)
  HXRT_PERF_NIGHTLY_PORTABLE_METAL_HOT_LOOP_INPROC_MAX
                            Nightly hard-fail portable/metal hot_loop_inproc runtime convergence max ratio (default: 1.08)
  HXRT_PERF_NIGHTLY_PORTABLE_METAL_BYTES_MAX
                            Nightly warning target for portable/metal bytes runtime convergence ratio (default: 1.08)
  HXRT_PERF_NIGHTLY_PORTABLE_METAL_JSON_MAX
                            Nightly hard-fail portable/metal json-family runtime convergence max ratio (default: 1.12)
  HXRT_PERF_NIGHTLY_PORTABLE_METAL_INT64_MAX
                            Nightly hard-fail portable/metal int64 runtime convergence max ratio (default: 1.08)

Notes:
  bytes vs pure-Rust runtime ratios are warning/artifact signals only because this microbench is
  sensitive to runner scheduler/cache noise. The bytes portable/metal convergence ratio uses the
  same warning/artifact policy. Hard gates still enforce bytes binary size.
USAGE
}

log() {
  printf '[hxrt-perf] %s\n' "$*"
}

fail() {
  printf '[hxrt-perf] error: %s\n' "$*" >&2
  exit 2
}

display_path() {
  local input="$1"
  if [[ "$input" == "$invocation_dir" ]]; then
    printf ".\n"
  elif [[ "$input" == "$invocation_dir/"* ]]; then
    printf ".%s\n" "${input#"$invocation_dir"}"
  elif [[ "$input" == "$root_dir" ]]; then
    printf ".\n"
  elif [[ "$input" == "$root_dir/"* ]]; then
    printf "%s\n" "${input#"$root_dir/"}"
  else
    printf "[external:%s]\n" "$(basename "$input")"
  fi
}

is_truthy() {
  local value="${1:-}"
  case "$value" in
    1|true|TRUE|yes|YES|on|ON)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

require_command() {
  local cmd="$1"
  if ! command -v "$cmd" >/dev/null 2>&1; then
    fail "required command not found: $cmd"
  fi
}

filesize_bytes() {
  local file="$1"
  if stat -f%z "$file" >/dev/null 2>&1; then
    stat -f%z "$file"
  else
    stat -c%s "$file"
  fi
}

stripped_size_bytes() {
  local file="$1"
  local tmp="${file}.hxrt-perf-strip.tmp"
  cp "$file" "$tmp"
  if strip -x "$tmp" >/dev/null 2>&1; then
    :
  elif strip --strip-unneeded "$tmp" >/dev/null 2>&1; then
    :
  elif strip "$tmp" >/dev/null 2>&1; then
    :
  fi
  local out
  out="$(filesize_bytes "$tmp")"
  rm -f "$tmp"
  printf "%s\n" "$out"
}

extract_package_name() {
  local cargo_toml="$1"
  awk -F'=' '
    function trim(v) {
      sub(/^[ \t]+/, "", v)
      sub(/[ \t]+$/, "", v)
      return v
    }
    /^\[package\]/ { in_package = 1; next }
    /^\[/ {
      if (in_package == 1) {
        exit
      }
    }
    in_package == 1 && $1 ~ /^[ \t]*name[ \t]*$/ {
      value = trim($2)
      gsub(/"/, "", value)
      print value
      exit
    }
  ' "$cargo_toml"
}

measure_startup_ms() {
  local bin="$1"
  local iterations="$2"
  local timing_log="$3"

  ITER="$iterations" BIN="$bin" "$time_bin" -p bash -c '
    i=0
    while [ "$i" -lt "$ITER" ]; do
      "$BIN" >/dev/null 2>&1 || exit 1
      i=$((i + 1))
    done
  ' >/dev/null 2>"$timing_log"

  local real_seconds
  real_seconds="$(awk '/^real[[:space:]]+/ { print $2; exit }' "$timing_log")"
  if [[ -z "${real_seconds:-}" ]]; then
    fail "failed to parse startup timing from $(display_path "$timing_log")"
  fi

  awk -v real="$real_seconds" -v count="$iterations" 'BEGIN { printf "%.6f\n", (real * 1000.0) / count }'
}

measure_inprocess_stats_ms() {
  local bin="$1"
  local sample_count="$2"
  local timing_log="$3"
  local expected_stdout_hex="${4:-}"
  HXRT_PERF_BIN="$bin" HXRT_PERF_RUNS="$sample_count" HXRT_PERF_EXPECTED_STDOUT_HEX="$expected_stdout_hex" node <<'NODE' > "$timing_log"
const { spawnSync } = require("child_process");

const bin = process.env.HXRT_PERF_BIN || "";
const runs = Number(process.env.HXRT_PERF_RUNS || "0");
const expectedHex = process.env.HXRT_PERF_EXPECTED_STDOUT_HEX || "";
if (!bin || !Number.isInteger(runs) || runs <= 0) {
  console.error("invalid process-batch timing inputs");
  process.exit(2);
}
if (expectedHex && !/^(?:[0-9a-fA-F]{2})+$/.test(expectedHex)) {
  console.error("invalid expected benchmark checksum");
  process.exit(2);
}
const expectedOutput = expectedHex ? Buffer.from(expectedHex, "hex") : null;

const samplesMs = [];
for (let i = 0; i < runs; i += 1) {
  const startedNs = process.hrtime.bigint();
  const runResult = spawnSync(bin, [], {
    stdio: expectedOutput ? ["ignore", "pipe", "pipe"] : "ignore",
    maxBuffer: 1024 * 1024,
  });
  const elapsedNs = Number(process.hrtime.bigint() - startedNs);
  if (runResult.error) {
    console.error(runResult.error.message);
    process.exit(1);
  }
  if (runResult.status !== 0) {
    process.exit(runResult.status || 1);
  }
  if (expectedOutput && !runResult.stdout.equals(expectedOutput)) {
    console.error("benchmark stdout did not match the expected checksum");
    process.exit(1);
  }
  samplesMs.push(elapsedNs / 1e6);
}

function median(values) {
  if (values.length === 0) {
    return 0;
  }
  const sorted = [...values].sort((a, b) => a - b);
  const mid = Math.floor(sorted.length / 2);
  if (sorted.length % 2 === 0) {
    return (sorted[mid - 1] + sorted[mid]) / 2;
  }
  return sorted[mid];
}

const meanMs = samplesMs.reduce((sum, value) => sum + value, 0) / samplesMs.length;
const medianMs = median(samplesMs);
const deviations = samplesMs.map((value) => Math.abs(value - medianMs));
const madMs = median(deviations);
const metricMs = medianMs;
process.stdout.write(`${metricMs.toFixed(6)}\t${meanMs.toFixed(6)}\t${medianMs.toFixed(6)}\t${madMs.toFixed(6)}\n`);
NODE

  local stats_line
  stats_line="$(tr -d '\r' < "$timing_log" | tail -n 1)"
  if [[ -z "${stats_line:-}" ]]; then
    fail "failed to parse process-batch timing from $(display_path "$timing_log")"
  fi
  printf "%s\n" "$stats_line"
}

write_pure_hello_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_hello"
version = "0.1.0"
edition = "2021"

[dependencies]
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
fn main() {
    println!("hi");
}
EOF
}

write_pure_array_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_array"
version = "0.1.0"
edition = "2021"

[dependencies]
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
fn main() {
    let xs = [1, 2, 3];
    let mut sum = 0;
    for x in xs {
        sum += x;
    }
    println!("{}", sum);
}
EOF
}

write_pure_hot_loop_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_hot_loop"
version = "0.1.0"
edition = "2021"

[dependencies]
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
fn main() {
    let millis = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0);
    let seed = (millis as i32) & 0xFFFF;
    let mut acc = seed;
    let mut i: i32 = 0;
    while i < 4_000_000 {
        acc = (acc + (((i * 31) ^ (i >> 3)) & 0x7FFF_FFFF)) & 0x7FFF_FFFF;
        i += 1;
    }
    if acc == seed - 1 {
        println!("unreachable");
    }
}
EOF
}

write_pure_hot_loop_inproc_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_hot_loop_inproc"
version = "0.1.0"
edition = "2021"

[dependencies]
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
use std::hint::black_box;
use std::io::{self, Write};

fn crunch(mut acc: i32, n: i32) -> i32 {
    let mut i: i32 = 0;
    while i < n {
        acc = acc.wrapping_add((i * 31 ^ (i as u32 >> 3) as i32) & 0x7fff_ffff) & 0x7fff_ffff;
        i += 1;
    }
    acc
}

fn main() {
    // Keep the real inputs opaque to optimization without putting a barrier
    // inside the arithmetic kernel. The checked output makes the result useful.
    let inner_iters = black_box(4_000_000);
    let outer_runs = black_box(24);
    let seed = black_box(0x2bad);
    let mut acc = crunch(seed, 1_024);

    let mut run: i32 = 0;
    while run < outer_runs {
        acc = crunch(acc.wrapping_add(run) & 0x7fff_ffff, inner_iters);
        run += 1;
    }

    io::stdout().write_all(&acc.to_le_bytes()).expect("write benchmark checksum");
}
EOF
}

write_pure_bytes_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_bytes"
version = "0.1.0"
edition = "2021"

[dependencies]
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
fn write_i32_le(buf: &mut [u8], pos: usize, value: i32) {
    let bytes = value.to_le_bytes();
    buf[pos..pos + 4].copy_from_slice(&bytes);
}

fn read_i32_le(buf: &[u8], pos: usize) -> i32 {
    i32::from_le_bytes([buf[pos], buf[pos + 1], buf[pos + 2], buf[pos + 3]])
}

fn crunch(seed: i32) -> i32 {
    const BUFFER_LEN: usize = 4096;
    const OUTER_RUNS: usize = 24;
    const INNER_RUNS: usize = 32;

    let mut bytes = vec![0u8; BUFFER_LEN];
    let mut acc = seed;

    for run in 0..OUTER_RUNS {
        bytes.fill(((acc.wrapping_add(run as i32)) & 0xFF) as u8);
        for inner in 0..INNER_RUNS {
            let pos = (inner * 128) % (BUFFER_LEN - 4);
            let word = acc
                .wrapping_add((inner as i32).wrapping_mul(1_103_515_245))
                .wrapping_add((run as i32).wrapping_mul(12_345))
                & 0x7FFF_FFFF;
            write_i32_le(&mut bytes, pos, word);
            acc = (acc ^ read_i32_le(&bytes, pos)) & 0x7FFF_FFFF;
            let byte_index = pos + 1;
            bytes[byte_index] = ((acc + inner as i32 + run as i32) & 0xFF) as u8;
            acc = (acc + bytes[byte_index] as i32 + bytes.len() as i32) & 0x7FFF_FFFF;
        }
    }

    acc
}

fn main() {
    let millis = std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map(|d| d.as_millis() as i64)
        .unwrap_or(0);
    let seed = (millis as i32) & 0x7FFF_FFFF;
    let acc = crunch(seed);
    if acc == -1 {
        println!("unreachable");
    }
}
EOF
}

write_pure_json_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_json"
version = "0.1.0"
edition = "2021"

[dependencies]
serde_json = "1"
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
use serde_json::{json, Value};

fn crunch() -> i32 {
    const OUTER_RUNS: i32 = 18;
    const INNER_RUNS: i32 = 40;

    let mut acc = 0i32;
    let mut run = 0i32;
    while run < OUTER_RUNS {
        let mut inner = 0i32;
        while inner < INNER_RUNS {
            let payload = json!({
                "id": run * INNER_RUNS + inner,
                "label": format!("json-{}-{}", run, inner),
                "flags": [inner % 2 == 0, inner % 3 == 0, inner % 5 == 0],
                "nested": {
                    "count": acc + inner,
                    "tag": format!("tag-{}", run & 7),
                }
            });
            let encoded = serde_json::to_string(&payload).expect("encode payload");
            acc = (acc + encoded.len() as i32) & 0x7FFF_FFFF;
            let decoded: Value = serde_json::from_str(&encoded).expect("decode payload");
            let round_trip = serde_json::to_string(&decoded).expect("reencode payload");
            acc = (acc ^ round_trip.len() as i32) & 0x7FFF_FFFF;
            inner += 1;
        }
        run += 1;
    }
    acc
}

fn main() {
    let acc = crunch();
    if acc == -1 {
        println!("unreachable");
    }
}
EOF
}

write_pure_json_schema_validate_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_json_schema_validate"
version = "0.1.0"
edition = "2021"

[dependencies]
serde_json = "1"
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
use serde_json::Value;

struct NestedPayload {
    count: i32,
    tag: String,
}

struct ValidatedPayload {
    id: i32,
    label: String,
    active: bool,
    flags: Vec<bool>,
    weights: Vec<f64>,
    nested: NestedPayload,
    empty_was_null: bool,
}

fn crunch() -> i32 {
    const OUTER_RUNS: i32 = 18;
    const INNER_RUNS: i32 = 40;

    let mut acc = 0i32;
    let mut run = 0i32;
    while run < OUTER_RUNS {
        let mut inner = 0i32;
        while inner < INNER_RUNS {
            let parsed: Value = serde_json::from_str(&build_json(run, inner, acc)).expect("parse schema payload");
            let payload = validate_payload(&parsed);
            acc = fold_payload(acc, &payload);
            inner += 1;
        }
        run += 1;
    }
    acc
}

fn build_json(run: i32, inner: i32, acc: i32) -> String {
    const INNER_RUNS: i32 = 40;
    let id = run * INNER_RUNS + inner;
    let label = format!("schema-{run}-{inner}");
    let active = inner % 2 == 0;
    let flag_a = inner % 2 == 0;
    let flag_b = inner % 3 == 0;
    let flag_c = inner % 5 == 0;
    let weight_a = id % 17;
    let weight_b = (acc + inner) % 23;
    let weight_c = (run + inner) % 29;
    let count = acc + inner;
    let tag = format!("tag-{}", run & 7);
    format!(
        "{{\"id\":{id},\"label\":\"{label}\",\"active\":{active},\"flags\":[{flag_a},{flag_b},{flag_c}],\"weights\":[{weight_a},{weight_b},{weight_c}],\"nested\":{{\"count\":{count},\"tag\":\"{tag}\"}},\"empty\":null}}"
    )
}

fn validate_payload(value: &Value) -> ValidatedPayload {
    ValidatedPayload {
        id: expect_i32(object_field(value, "id")),
        label: expect_string(object_field(value, "label")).to_owned(),
        active: expect_bool(object_field(value, "active")),
        flags: expect_bool_array(object_field(value, "flags")),
        weights: expect_number_array(object_field(value, "weights")),
        nested: validate_nested(object_field(value, "nested")),
        empty_was_null: expect_null(object_field(value, "empty")),
    }
}

fn validate_nested(value: &Value) -> NestedPayload {
    NestedPayload {
        count: expect_i32(object_field(value, "count")),
        tag: expect_string(object_field(value, "tag")).to_owned(),
    }
}

fn fold_payload(acc: i32, payload: &ValidatedPayload) -> i32 {
    let mut next = (acc
        + payload.id
        + payload.label.len() as i32
        + payload.nested.count
        + payload.nested.tag.len() as i32)
        & 0x7FFF_FFFF;
    next = (next + if payload.active { 17 } else { 3 }) & 0x7FFF_FFFF;
    for flag in &payload.flags {
        next = (next ^ if *flag { 0x55 } else { 0x33 }) & 0x7FFF_FFFF;
    }
    for weight in &payload.weights {
        next = (next + (*weight * 3.0) as i32) & 0x7FFF_FFFF;
    }
    if payload.empty_was_null {
        next = (next + 7) & 0x7FFF_FFFF;
    }
    next
}

fn object_field<'a>(value: &'a Value, name: &str) -> &'a Value {
    value
        .as_object()
        .and_then(|object| object.get(name))
        .unwrap_or_else(|| panic!("missing object field: {name}"))
}

fn expect_bool_array(value: &Value) -> Vec<bool> {
    value
        .as_array()
        .unwrap_or_else(|| panic!("expected bool array"))
        .iter()
        .map(expect_bool)
        .collect()
}

fn expect_number_array(value: &Value) -> Vec<f64> {
    value
        .as_array()
        .unwrap_or_else(|| panic!("expected number array"))
        .iter()
        .map(expect_number)
        .collect()
}

fn expect_bool(value: &Value) -> bool {
    value.as_bool().unwrap_or_else(|| panic!("expected bool"))
}

fn expect_i32(value: &Value) -> i32 {
    value
        .as_i64()
        .unwrap_or_else(|| panic!("expected int")) as i32
}

fn expect_number(value: &Value) -> f64 {
    value.as_f64().unwrap_or_else(|| panic!("expected number"))
}

fn expect_string(value: &Value) -> &str {
    value.as_str().unwrap_or_else(|| panic!("expected string"))
}

fn expect_null(value: &Value) -> bool {
    if value.is_null() {
        true
    } else {
        panic!("expected null")
    }
}

fn main() {
    let acc = crunch();
    if acc == -1 {
        println!("unreachable");
    }
}
EOF
}

write_pure_int64_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_int64"
version = "0.1.0"
edition = "2021"

[dependencies]
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
fn ushr_i64(value: i64, shift: u32) -> i64 {
    ((value as u64) >> shift) as i64
}

fn crunch(seed: i64) -> i64 {
    const INNER_ITERS: i32 = 80_000;
    const OUTER_RUNS: i32 = 40;

    let mut acc = seed;
    let mut run = 0i32;
    while run < OUTER_RUNS {
        let mut i = 0i32;
        while i < INNER_ITERS {
            let step = ((i * 31) ^ ((i as u32 >> 3) as i32) ^ run) as i64;
            acc = acc.wrapping_add(step) ^ step.wrapping_shl((i & 7) as u32);
            acc = acc.wrapping_sub(ushr_i64(step, 1));
            acc = acc.wrapping_add((run + i) as i64);
            i += 1;
        }
        run += 1;
    }
    acc
}

fn main() {
    let seed = (((0x1357_9BDFu64) << 32) | 0x2468_ACE0u64) as i64;
    let acc = crunch(seed);
    if acc == -1 {
        println!("unreachable");
    }
}
EOF
}
# Strings (haxe_rust-j7q4): the handwritten reference for test/perf/strings. Idiomatic Rust: owned
# `String` fields cloned when a record is copied, `&str` borrows for reads, local copies, arguments, and
# split fields, `push_str` accumulators, and an `Arc<Vec<String>>` shared by the reader threads. It
# writes the same four-byte checksum (and accepts the same optional case name);
# perf-strings-observability.test.js checks both against an independent replay.
write_pure_strings_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_strings"
version = "0.1.0"
edition = "2021"

[dependencies]
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
use std::collections::HashMap;
use std::hint::black_box;
use std::io::Write;
use std::sync::Arc;

#[derive(Clone)]
struct Contact {
    name: String,
    email: String,
}

fn mix(acc: i32, value: i32) -> i32 {
    (acc * 33 + value) & 0xFF_FFFF
}

fn len(s: &str) -> i32 {
    s.chars().count() as i32
}

fn dto_copy(contacts: &[Contact], rounds: i32) -> i32 {
    let mut acc = 0;
    for round in 0..rounds {
        let copies: Vec<Contact> = contacts.iter().cloned().collect();
        let sample = &copies[round as usize % copies.len()];
        acc = mix(acc, copies.len() as i32 + len(&sample.name) + len(&sample.email) + round);
    }
    acc
}

fn dto_read(contacts: &[Contact], rounds: i32) -> i32 {
    let mut acc = 0;
    for round in 0..rounds {
        for contact in contacts {
            acc = mix(acc, len(&contact.name) + len(&contact.email) + round);
        }
    }
    acc
}

fn pair_length(left: &str, right: &str) -> i32 {
    len(left) + len(right)
}

fn copies(words: &[String], rounds: i32) -> i32 {
    let mut acc = 0;
    for round in 0..rounds {
        for word in words {
            let first: &str = word;
            let second = first;
            acc = mix(acc, pair_length(first, second));
            acc = mix(acc, len(first) + round);
        }
    }
    acc
}

fn map_counts(words: &[String], rounds: i32) -> i32 {
    let mut counts: HashMap<String, i32> = HashMap::new();
    for _ in 0..rounds {
        for word in words {
            match counts.get_mut(word.as_str()) {
                Some(seen) => *seen += 1,
                None => {
                    counts.insert(word.clone(), 1);
                }
            }
        }
    }
    words.iter().fold(0, |acc, word| mix(acc, counts[word.as_str()]))
}

fn concat(words: &[String], rounds: i32) -> i32 {
    let mut acc = 0;
    for _ in 0..rounds {
        for pair in words.windows(2) {
            let joined = format!("{}/{}", pair[0], pair[1]);
            acc = mix(acc, len(&joined));
        }
    }
    acc
}

fn interpolate(words: &[String], rounds: i32) -> i32 {
    let mut acc = 0;
    for _ in 0..rounds {
        for pair in words.windows(2) {
            let label = format!("{}={};", pair[0], pair[1]);
            acc = mix(acc, len(&label));
        }
    }
    acc
}

fn append(words: &[String], rounds: i32, pieces: i32) -> i32 {
    let mut acc = 0;
    for round in 0..rounds {
        let mut text = String::new();
        for i in 0..pieces {
            text.push_str(&words[((i + round) as usize) % words.len()]);
        }
        acc = mix(acc, len(&text));
    }
    acc
}

fn buffer(words: &[String], rounds: i32, pieces: i32) -> i32 {
    let mut acc = 0;
    for round in 0..rounds {
        let mut buf = String::new();
        for i in 0..pieces {
            buf.push_str(&words[((i + round) as usize) % words.len()]);
            buf.push(',');
        }
        acc = mix(acc, len(&buf));
    }
    acc
}

fn split_join(words: &[String], rounds: i32, pieces: i32) -> i32 {
    let line = words[..pieces as usize].join(",");
    let mut acc = 0;
    for round in 0..rounds {
        let fields: Vec<&str> = line.split(',').collect();
        let back = fields.join(";");
        acc = mix(acc, fields.len() as i32 + len(&back) + round);
    }
    acc
}

fn threads(words: &Arc<Vec<String>>, thread_count: i32, rounds: i32) -> i32 {
    let handles: Vec<_> = (0..thread_count)
        .map(|t| {
            let words = Arc::clone(words);
            std::thread::spawn(move || {
                let mut local = 0;
                for _ in 0..rounds {
                    for i in 0..words.len() {
                        let word = &words[(i + t as usize * 7) % words.len()];
                        local = mix(local, len(word) + t);
                    }
                }
                local
            })
        })
        .collect();
    handles
        .into_iter()
        .fold(0, |sum, handle| (sum + handle.join().expect("reader thread")) & 0xFF_FFFF)
}

fn run_case(name: &str, words: &Arc<Vec<String>>, contacts: &[Contact]) -> i32 {
    match name {
        "dto_copy" => dto_copy(contacts, black_box(80)),
        "dto_read" => dto_read(contacts, black_box(300)),
        "copies" => copies(words, black_box(240)),
        "map" => map_counts(words, black_box(100)),
        "concat" => concat(words, black_box(120)),
        "interp" => interpolate(words, black_box(120)),
        "append" => append(words, black_box(160), black_box(400)),
        "buf" => buffer(words, black_box(160), black_box(400)),
        "split_join" => split_join(words, black_box(240), black_box(200)),
        "threads" => threads(words, black_box(4), black_box(80)),
        _ => -1,
    }
}

const CASES: [&str; 10] = [
    "dto_copy", "dto_read", "copies", "map", "concat", "interp", "append", "buf", "split_join", "threads",
];

fn main() {
    let count = black_box(2_000i32);
    let words: Arc<Vec<String>> = Arc::new(
        (0..count)
            .map(|i| format!("w{}{}", (i * 7919) % 10007, if i % 3 == 0 { "-x" } else { "" }))
            .collect(),
    );
    let contacts: Vec<Contact> = (0..count)
        .map(|i| Contact { name: format!("name-{}", i), email: format!("user{}@example.com", i) })
        .collect();
    let only = std::env::args().nth(1);
    let mut acc = 0;
    for name in CASES {
        if only.as_deref().map_or(true, |selected| selected == name) {
            acc = mix(acc, run_case(name, &words, &contacts));
        }
    }
    std::io::stdout().write_all(&acc.to_le_bytes()).expect("write checksum");
}
EOF
}

# Particles (haxe_rust-jdio): 10,000 2D particles advanced 1,000 steps with value-returning vector
# methods. Two handwritten references bracket the Haxe @:rustStruct lanes: idiomatic Rust (a Copy
# struct in a Vec, the speed of light) and a fair object model (every vector a separate
# Rc<RefCell<..>> allocation, what reference semantics cost when written by hand). Both write the
# same four-byte checksum as test/perf/particles; perf-particles-observability.test.js checks it
# against an analytic oracle.
write_pure_particles_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_particles"
version = "0.1.0"
edition = "2021"

[dependencies]
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
use std::hint::black_box;
use std::io::Write;

#[derive(Clone, Copy)]
struct Vec2 {
    x: f64,
    y: f64,
}

impl Vec2 {
    fn add(self, o: Vec2) -> Vec2 {
        Vec2 { x: self.x + o.x, y: self.y + o.y }
    }

    fn scale(self, k: f64) -> Vec2 {
        Vec2 { x: self.x * k, y: self.y * k }
    }
}

fn main() {
    let count = black_box(10_000i32);
    let steps = black_box(1_000i32);
    let dt = black_box(0.01f64);
    let mut pos: Vec<Vec2> = (0..count).map(|i| Vec2 { x: i as f64 * 0.5, y: i as f64 * 0.25 }).collect();
    let vel: Vec<Vec2> = (0..count)
        .map(|i| Vec2 { x: 1.0 + (i % 7) as f64 * 0.01, y: 0.5 - (i % 5) as f64 * 0.01 })
        .collect();
    for _ in 0..steps {
        for i in 0..count as usize {
            pos[i] = pos[i].add(vel[i].scale(dt));
        }
    }
    let mut sum = 0.0f64;
    for p in &pos {
        sum += p.x + p.y;
    }
    let checksum = sum as i32;
    std::io::stdout().write_all(&checksum.to_le_bytes()).expect("write checksum");
}
EOF
}

write_pure_particles_rc_crate() {
  local crate_dir="$1"
  mkdir -p "$crate_dir/src"
  cat > "$crate_dir/Cargo.toml" <<'EOF'
[package]
name = "pure_particles_rc"
version = "0.1.0"
edition = "2021"

[dependencies]
EOF
  cat > "$crate_dir/src/main.rs" <<'EOF'
use std::cell::RefCell;
use std::hint::black_box;
use std::io::Write;
use std::rc::Rc;

struct Vec2 {
    x: f64,
    y: f64,
}

type Vec2Ref = Rc<RefCell<Vec2>>;

fn vec2(x: f64, y: f64) -> Vec2Ref {
    Rc::new(RefCell::new(Vec2 { x, y }))
}

fn add(a: &Vec2Ref, b: &Vec2Ref) -> Vec2Ref {
    let (a, b) = (a.borrow(), b.borrow());
    vec2(a.x + b.x, a.y + b.y)
}

fn scale(a: &Vec2Ref, k: f64) -> Vec2Ref {
    let a = a.borrow();
    vec2(a.x * k, a.y * k)
}

fn main() {
    let count = black_box(10_000i32);
    let steps = black_box(1_000i32);
    let dt = black_box(0.01f64);
    let mut pos: Vec<Vec2Ref> = (0..count).map(|i| vec2(i as f64 * 0.5, i as f64 * 0.25)).collect();
    let vel: Vec<Vec2Ref> = (0..count)
        .map(|i| vec2(1.0 + (i % 7) as f64 * 0.01, 0.5 - (i % 5) as f64 * 0.01))
        .collect();
    for _ in 0..steps {
        for i in 0..count as usize {
            let next = add(&pos[i], &scale(&vel[i], dt));
            pos[i] = next;
        }
    }
    let mut sum = 0.0f64;
    for p in &pos {
        let p = p.borrow();
        sum += p.x + p.y;
    }
    let checksum = sum as i32;
    std::io::stdout().write_all(&checksum.to_le_bytes()).expect("write checksum");
}
EOF
}

update_baseline=0
keep_work=0
gate_mode="${HXRT_PERF_GATE_MODE:-soft}"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --update-baseline)
      update_baseline=1
      shift
      ;;
    --keep-work)
      keep_work=1
      shift
      ;;
    --gate-mode)
      if [[ $# -lt 2 ]]; then
        fail "--gate-mode requires one argument: soft|pr|nightly"
      fi
      gate_mode="$2"
      shift 2
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      fail "unknown argument: $1"
      ;;
  esac
done

case "$gate_mode" in
  soft|pr|nightly)
    ;;
  *)
    fail "invalid gate mode: $gate_mode (expected soft|pr|nightly)"
    ;;
esac

haxe_bin="${HAXE_BIN:-haxe}"
cargo_bin="${CARGO_BIN:-cargo}"
cache_root="${HXRT_PERF_CACHE_DIR:-$root_dir/.cache/perf-hxrt}"
baseline_file="${HXRT_PERF_BASELINE_FILE:-$root_dir/scripts/ci/perf/hxrt-baseline.json}"
baseline_display="$(display_path "$baseline_file")"
size_warn_pct="${HXRT_PERF_SIZE_WARN_PCT:-5}"
runtime_warn_pct="${HXRT_PERF_RUNTIME_WARN_PCT:-10}"
hello_iters="${HXRT_PERF_HELLO_ITERS:-300}"
array_iters="${HXRT_PERF_ARRAY_ITERS:-300}"
hot_loop_iters="${HXRT_PERF_HOT_LOOP_ITERS:-300}"
hot_loop_inproc_runs="${HXRT_PERF_HOT_LOOP_INPROC_RUNS:-80}"
hot_loop_no_hxrt_inproc_runs="${HXRT_PERF_HOT_LOOP_NO_HXRT_INPROC_RUNS:-20}"
bytes_inproc_runs="${HXRT_PERF_BYTES_INPROC_RUNS:-60}"
json_inproc_runs="${HXRT_PERF_JSON_INPROC_RUNS:-60}"
int64_inproc_runs="${HXRT_PERF_INT64_INPROC_RUNS:-20}"
particles_inproc_runs="${HXRT_PERF_PARTICLES_INPROC_RUNS:-15}"
strings_inproc_runs="${HXRT_PERF_STRINGS_INPROC_RUNS:-15}"
chat_iters="${HXRT_PERF_CHAT_ITERS:-40}"
pr_size_fail_pct="${HXRT_PERF_PR_SIZE_FAIL_PCT:-20}"
pr_runtime_fail_pct="${HXRT_PERF_PR_RUNTIME_FAIL_PCT:-25}"
pr_portable_metal_array_max="${HXRT_PERF_PR_PORTABLE_METAL_ARRAY_MAX:-1.20}"
pr_portable_metal_hot_loop_inproc_max="${HXRT_PERF_PR_PORTABLE_METAL_HOT_LOOP_INPROC_MAX:-1.10}"
pr_portable_metal_bytes_max="${HXRT_PERF_PR_PORTABLE_METAL_BYTES_MAX:-1.20}"
pr_portable_metal_json_max="${HXRT_PERF_PR_PORTABLE_METAL_JSON_MAX:-1.25}"
pr_portable_metal_int64_max="${HXRT_PERF_PR_PORTABLE_METAL_INT64_MAX:-1.20}"
nightly_size_fail_pct="${HXRT_PERF_NIGHTLY_SIZE_FAIL_PCT:-8}"
nightly_runtime_fail_pct="${HXRT_PERF_NIGHTLY_RUNTIME_FAIL_PCT:-15}"
nightly_portable_metal_array_max="${HXRT_PERF_NIGHTLY_PORTABLE_METAL_ARRAY_MAX:-1.08}"
nightly_portable_metal_hot_loop_inproc_max="${HXRT_PERF_NIGHTLY_PORTABLE_METAL_HOT_LOOP_INPROC_MAX:-1.08}"
nightly_portable_metal_bytes_max="${HXRT_PERF_NIGHTLY_PORTABLE_METAL_BYTES_MAX:-1.08}"
nightly_portable_metal_json_max="${HXRT_PERF_NIGHTLY_PORTABLE_METAL_JSON_MAX:-1.12}"
nightly_portable_metal_int64_max="${HXRT_PERF_NIGHTLY_PORTABLE_METAL_INT64_MAX:-1.08}"
portable_metal_array_max="${HXRT_PERF_PORTABLE_METAL_ARRAY_MAX:-1.08}"
portable_metal_hot_loop_inproc_max="${HXRT_PERF_PORTABLE_METAL_HOT_LOOP_INPROC_MAX:-1.05}"
portable_metal_bytes_max="${HXRT_PERF_PORTABLE_METAL_BYTES_MAX:-1.08}"
portable_metal_json_max="${HXRT_PERF_PORTABLE_METAL_JSON_MAX:-1.12}"
portable_metal_int64_max="${HXRT_PERF_PORTABLE_METAL_INT64_MAX:-1.08}"
if [[ -x /usr/bin/time ]]; then
  time_bin="/usr/bin/time"
else
  fail "required timing command not found: /usr/bin/time"
fi

require_command "$haxe_bin"
require_command "$cargo_bin"
require_command node

work_dir="$cache_root/work"
results_dir="$cache_root/results"
metrics_tsv="$results_dir/raw_metrics.tsv"
current_json="$results_dir/current.json"
comparison_json="$results_dir/comparison.json"
summary_md="$results_dir/summary.md"
warnings_txt="$results_dir/warnings.txt"
failures_txt="$results_dir/failures.txt"

cleanup() {
  local original_exit="${1:-0}"
  if [[ "$keep_work" -eq 1 ]] || is_truthy "${KEEP_ARTIFACTS:-0}"; then
    log "keeping work dir: $(display_path "$work_dir")"
    return "$original_exit"
  fi
  rm -rf "$work_dir"
  return "$original_exit"
}

trap 'cleanup $?' EXIT

rm -rf "$work_dir"
mkdir -p "$work_dir" "$results_dir"
mkdir -p "$(dirname "$baseline_file")"

printf "id\tcase\tprofile\tkind\tbinary_bytes\tstripped_bytes\truntime_mode\truntime_metric_ms\truntime_mean_ms\truntime_median_ms\truntime_mad_ms\truntime_iterations\n" > "$metrics_tsv"

log "collecting metrics (results: $(display_path "$results_dir"))"

declare -a profiles=(portable metal)

record_metric_row() {
  local id="$1"
  local case_name="$2"
  local profile="$3"
  local kind="$4"
  local bin_path="$5"
  local runtime_mode="$6"
  local runtime_metric_ms="$7"
  local runtime_mean_ms="$8"
  local runtime_median_ms="$9"
  local runtime_mad_ms="${10}"
  local runtime_iterations="${11}"

  if [[ ! -f "$bin_path" ]]; then
    fail "binary not found: $(display_path "$bin_path")"
  fi

  local bin_bytes
  bin_bytes="$(filesize_bytes "$bin_path")"
  local stripped_bytes
  stripped_bytes="$(stripped_size_bytes "$bin_path")"

  printf "%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\t%s\n" \
    "$id" "$case_name" "$profile" "$kind" \
    "$bin_bytes" "$stripped_bytes" \
    "$runtime_mode" "$runtime_metric_ms" "$runtime_mean_ms" "$runtime_median_ms" "$runtime_mad_ms" "$runtime_iterations" >> "$metrics_tsv"
}

record_metric_startup() {
  local id="$1"
  local case_name="$2"
  local profile="$3"
  local kind="$4"
  local bin_path="$5"
  local iterations="$6"
  local startup_log="$7"

  local runtime_avg_ms
  runtime_avg_ms="$(measure_startup_ms "$bin_path" "$iterations" "$startup_log")"
  record_metric_row "$id" "$case_name" "$profile" "$kind" "$bin_path" "startup" \
    "$runtime_avg_ms" "$runtime_avg_ms" "$runtime_avg_ms" "0.000000" "$iterations"
}

record_metric_inproc() {
  local id="$1"
  local case_name="$2"
  local profile="$3"
  local kind="$4"
  local bin_path="$5"
  local run_count="$6"
  local output_log="$7"
  local expected_stdout_hex=""
  case "$case_name" in
    hot_loop_inproc|hot_loop_no_hxrt)
      # Independent summation oracle: perf-hot-loop-observability.test.js.
      expected_stdout_hex="c10a3700"
      ;;
    particles)
      # Analytic oracle (truncated coordinate sum 37,647,249): perf-particles-observability.test.js.
      expected_stdout_hex="91733e02"
      ;;
    strings)
      # Independent JavaScript replay of every case: perf-strings-observability.test.js.
      expected_stdout_hex="b8149500"
      ;;
  esac

  local runtime_metric_ms
  local runtime_mean_ms
  local runtime_median_ms
  local runtime_mad_ms
  IFS=$'\t' read -r runtime_metric_ms runtime_mean_ms runtime_median_ms runtime_mad_ms < <(
    measure_inprocess_stats_ms "$bin_path" "$run_count" "$output_log" "$expected_stdout_hex"
  )
  if [[ -z "${runtime_metric_ms:-}" || -z "${runtime_mean_ms:-}" || -z "${runtime_median_ms:-}" || -z "${runtime_mad_ms:-}" ]]; then
    fail "failed to parse process-batch timing stats from $(display_path "$output_log")"
  fi
  record_metric_row "$id" "$case_name" "$profile" "$kind" "$bin_path" "inproc" \
    "$runtime_metric_ms" "$runtime_mean_ms" "$runtime_median_ms" "$runtime_mad_ms" "$run_count"
}

for profile in "${profiles[@]}"; do
  log "hello case ($profile)"
  case_dir="$work_dir/hello/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  if [[ "$profile" == "metal" ]]; then
    "$haxe_bin" -cp "$root_dir/examples/hello" -lib reflaxe.rust \
      -D reflaxe_rust_strict_examples \
      -D "reflaxe_rust_profile=$profile" \
      -D rust_metal_allow_fallback \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  else
    "$haxe_bin" -cp "$root_dir/examples/hello" -lib reflaxe.rust \
      -D reflaxe_rust_strict_examples \
      -D "reflaxe_rust_profile=$profile" \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  fi
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_startup "hello_haxe_${profile}" "hello" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$hello_iters" "$case_dir/startup.time"
done

log "hello pure rust baseline"
hello_pure_dir="$work_dir/hello/pure"
hello_pure_target="$hello_pure_dir/target"
write_pure_hello_crate "$hello_pure_dir"
CARGO_TARGET_DIR="$hello_pure_target" "$cargo_bin" build --manifest-path "$hello_pure_dir/Cargo.toml" --release -q
record_metric_startup "hello_pure_rust" "hello" "pure" "pure_rust" \
  "$hello_pure_target/release/pure_hello" "$hello_iters" "$hello_pure_dir/startup.time"

for profile in "${profiles[@]}"; do
  log "array case ($profile)"
  case_dir="$work_dir/array/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  if [[ "$profile" == "metal" ]]; then
    "$haxe_bin" -cp "$root_dir/test/snapshot/for_array" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D rust_metal_allow_fallback \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  else
    "$haxe_bin" -cp "$root_dir/test/snapshot/for_array" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  fi
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_startup "array_haxe_${profile}" "array" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$array_iters" "$case_dir/startup.time"
done

log "array pure rust baseline"
array_pure_dir="$work_dir/array/pure"
array_pure_target="$array_pure_dir/target"
write_pure_array_crate "$array_pure_dir"
CARGO_TARGET_DIR="$array_pure_target" "$cargo_bin" build --manifest-path "$array_pure_dir/Cargo.toml" --release -q
record_metric_startup "array_pure_rust" "array" "pure" "pure_rust" \
  "$array_pure_target/release/pure_array" "$array_iters" "$array_pure_dir/startup.time"

for profile in "${profiles[@]}"; do
  log "hot_loop case ($profile)"
  case_dir="$work_dir/hot_loop/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  if [[ "$profile" == "metal" ]]; then
    "$haxe_bin" -cp "$root_dir/test/perf/hot_loop" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D rust_metal_allow_fallback \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  else
    "$haxe_bin" -cp "$root_dir/test/perf/hot_loop" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  fi
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_startup "hot_loop_haxe_${profile}" "hot_loop" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$hot_loop_iters" "$case_dir/startup.time"
done

log "hot_loop pure rust baseline"
hot_loop_pure_dir="$work_dir/hot_loop/pure"
hot_loop_pure_target="$hot_loop_pure_dir/target"
write_pure_hot_loop_crate "$hot_loop_pure_dir"
CARGO_TARGET_DIR="$hot_loop_pure_target" "$cargo_bin" build --manifest-path "$hot_loop_pure_dir/Cargo.toml" --release -q
record_metric_startup "hot_loop_pure_rust" "hot_loop" "pure" "pure_rust" \
  "$hot_loop_pure_target/release/pure_hot_loop" "$hot_loop_iters" "$hot_loop_pure_dir/startup.time"

for profile in "${profiles[@]}"; do
  log "hot_loop_inproc case ($profile)"
  case_dir="$work_dir/hot_loop_inproc/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  if [[ "$profile" == "metal" ]]; then
    "$haxe_bin" -cp "$root_dir/test/perf/hot_loop_inproc" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D rust_metal_allow_fallback \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  else
    "$haxe_bin" -cp "$root_dir/test/perf/hot_loop_inproc" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  fi
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_inproc "hot_loop_inproc_haxe_${profile}" "hot_loop_inproc" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$hot_loop_inproc_runs" "$case_dir/inproc.out"
done

log "hot_loop_inproc pure rust baseline"
hot_loop_inproc_pure_dir="$work_dir/hot_loop_inproc/pure"
hot_loop_inproc_pure_target="$hot_loop_inproc_pure_dir/target"
write_pure_hot_loop_inproc_crate "$hot_loop_inproc_pure_dir"
CARGO_TARGET_DIR="$hot_loop_inproc_pure_target" "$cargo_bin" build --manifest-path "$hot_loop_inproc_pure_dir/Cargo.toml" --release -q
record_metric_inproc "hot_loop_inproc_pure_rust" "hot_loop_inproc" "pure" "pure_rust" \
  "$hot_loop_inproc_pure_target/release/pure_hot_loop_inproc" "$hot_loop_inproc_runs" "$hot_loop_inproc_pure_dir/inproc.out"

log "hot_loop_no_hxrt case (metal)"
hot_loop_no_hxrt_case_dir="$work_dir/hot_loop_no_hxrt/metal"
hot_loop_no_hxrt_out_dir="$hot_loop_no_hxrt_case_dir/out"
hot_loop_no_hxrt_target_dir="$hot_loop_no_hxrt_case_dir/target"
mkdir -p "$hot_loop_no_hxrt_case_dir"
"$haxe_bin" -cp "$root_dir/test/perf/hot_loop_inproc" -lib reflaxe.rust \
  -D reflaxe_rust_profile=metal \
  -D rust_no_hxrt \
  -D "rust_output=$hot_loop_no_hxrt_out_dir" \
  -D rust_no_build \
  -main Main >/dev/null
CARGO_TARGET_DIR="$hot_loop_no_hxrt_target_dir" "$cargo_bin" build --manifest-path "$hot_loop_no_hxrt_out_dir/Cargo.toml" --release -q
hot_loop_no_hxrt_package_name="$(extract_package_name "$hot_loop_no_hxrt_out_dir/Cargo.toml")"
[[ -n "$hot_loop_no_hxrt_package_name" ]] || fail "unable to parse package name in $(display_path "$hot_loop_no_hxrt_out_dir/Cargo.toml")"
record_metric_inproc "hot_loop_no_hxrt_haxe_metal" "hot_loop_no_hxrt" "metal" "haxe_no_hxrt" \
  "$hot_loop_no_hxrt_target_dir/release/$hot_loop_no_hxrt_package_name" "$hot_loop_no_hxrt_inproc_runs" "$hot_loop_no_hxrt_case_dir/inproc.out"

log "hot_loop_no_hxrt pure rust baseline"
hot_loop_no_hxrt_pure_dir="$work_dir/hot_loop_no_hxrt/pure"
hot_loop_no_hxrt_pure_target="$hot_loop_no_hxrt_pure_dir/target"
write_pure_hot_loop_inproc_crate "$hot_loop_no_hxrt_pure_dir"
CARGO_TARGET_DIR="$hot_loop_no_hxrt_pure_target" "$cargo_bin" build --manifest-path "$hot_loop_no_hxrt_pure_dir/Cargo.toml" --release -q
record_metric_inproc "hot_loop_no_hxrt_pure_rust" "hot_loop_no_hxrt" "pure" "pure_rust" \
  "$hot_loop_no_hxrt_pure_target/release/pure_hot_loop_inproc" "$hot_loop_no_hxrt_inproc_runs" "$hot_loop_no_hxrt_pure_dir/inproc.out"

for profile in "${profiles[@]}"; do
  log "bytes case ($profile)"
  case_dir="$work_dir/bytes/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  if [[ "$profile" == "metal" ]]; then
    "$haxe_bin" -cp "$root_dir/test/perf/bytes" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D rust_metal_allow_fallback \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  else
    "$haxe_bin" -cp "$root_dir/test/perf/bytes" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  fi
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_inproc "bytes_haxe_${profile}" "bytes" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$bytes_inproc_runs" "$case_dir/inproc.out"
done

log "bytes pure rust baseline"
bytes_pure_dir="$work_dir/bytes/pure"
bytes_pure_target="$bytes_pure_dir/target"
write_pure_bytes_crate "$bytes_pure_dir"
CARGO_TARGET_DIR="$bytes_pure_target" "$cargo_bin" build --manifest-path "$bytes_pure_dir/Cargo.toml" --release -q
record_metric_inproc "bytes_pure_rust" "bytes" "pure" "pure_rust" \
  "$bytes_pure_target/release/pure_bytes" "$bytes_inproc_runs" "$bytes_pure_dir/inproc.out"

for profile in "${profiles[@]}"; do
  log "json case ($profile)"
  case_dir="$work_dir/json/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  if [[ "$profile" == "metal" ]]; then
    "$haxe_bin" -cp "$root_dir/test/perf/json" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D rust_metal_allow_fallback \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  else
    "$haxe_bin" -cp "$root_dir/test/perf/json" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  fi
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_inproc "json_haxe_${profile}" "json" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$json_inproc_runs" "$case_dir/inproc.out"
done

log "json pure rust baseline"
json_pure_dir="$work_dir/json/pure"
json_pure_target="$json_pure_dir/target"
write_pure_json_crate "$json_pure_dir"
CARGO_TARGET_DIR="$json_pure_target" "$cargo_bin" build --manifest-path "$json_pure_dir/Cargo.toml" --release -q
record_metric_inproc "json_pure_rust" "json" "pure" "pure_rust" \
  "$json_pure_target/release/pure_json" "$json_inproc_runs" "$json_pure_dir/inproc.out"

for profile in "${profiles[@]}"; do
  log "json_schema_validate case ($profile)"
  case_dir="$work_dir/json_schema_validate/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  if [[ "$profile" == "metal" ]]; then
    "$haxe_bin" -cp "$root_dir/test/perf/json_schema_validate" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D rust_metal_allow_fallback \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  else
    "$haxe_bin" -cp "$root_dir/test/perf/json_schema_validate" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  fi
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_inproc "json_schema_validate_haxe_${profile}" "json_schema_validate" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$json_inproc_runs" "$case_dir/inproc.out"
done

log "json_schema_validate pure rust baseline"
json_schema_validate_pure_dir="$work_dir/json_schema_validate/pure"
json_schema_validate_pure_target="$json_schema_validate_pure_dir/target"
write_pure_json_schema_validate_crate "$json_schema_validate_pure_dir"
CARGO_TARGET_DIR="$json_schema_validate_pure_target" "$cargo_bin" build --manifest-path "$json_schema_validate_pure_dir/Cargo.toml" --release -q
record_metric_inproc "json_schema_validate_pure_rust" "json_schema_validate" "pure" "pure_rust" \
  "$json_schema_validate_pure_target/release/pure_json_schema_validate" "$json_inproc_runs" "$json_schema_validate_pure_dir/inproc.out"

for profile in "${profiles[@]}"; do
  log "int64 case ($profile)"
  case_dir="$work_dir/int64/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  if [[ "$profile" == "metal" ]]; then
    "$haxe_bin" -cp "$root_dir/test/perf/int64" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D rust_metal_allow_fallback \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  else
    "$haxe_bin" -cp "$root_dir/test/perf/int64" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
  fi
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_inproc "int64_haxe_${profile}" "int64" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$int64_inproc_runs" "$case_dir/inproc.out"
done

log "int64 pure rust baseline"
int64_pure_dir="$work_dir/int64/pure"
int64_pure_target="$int64_pure_dir/target"
write_pure_int64_crate "$int64_pure_dir"
CARGO_TARGET_DIR="$int64_pure_target" "$cargo_bin" build --manifest-path "$int64_pure_dir/Cargo.toml" --release -q
record_metric_inproc "int64_pure_rust" "int64" "pure" "pure_rust" \
  "$int64_pure_target/release/pure_int64" "$int64_inproc_runs" "$int64_pure_dir/inproc.out"

# Two Haxe lanes per profile: the `@:rustStruct` value struct (particles_haxe_*) and the same program as an
# ordinary class with reference semantics (particles_class_haxe_*, `-D particles_reference_class`). Without
# `@:rustStruct` the immutable vector would still be inferred as a value struct (haxe_rust-bvhj), so the class
# lane also disables that inference to keep measuring a shared class.
for profile in "${profiles[@]}"; do
  for variant in struct class; do
    log "particles case ($profile, $variant)"
    case_dir="$work_dir/particles/$variant/$profile"
    out_dir="$case_dir/out"
    target_dir="$case_dir/target"
    mkdir -p "$case_dir"
    # Expanded with ${array[@]+...} below: Bash 3.2 (macOS /bin/bash) rejects an empty array under set -u.
    variant_defines=()
    metric_id="particles_haxe_${profile}"
    if [[ "$variant" == "class" ]]; then
      variant_defines=(-D particles_reference_class -D rust_no_inferred_value_structs)
      metric_id="particles_class_haxe_${profile}"
    fi
    if [[ "$profile" == "metal" ]]; then
      variant_defines+=(-D rust_metal_allow_fallback)
    fi
    "$haxe_bin" -cp "$root_dir/test/perf/particles" -lib reflaxe.rust \
      -D "reflaxe_rust_profile=$profile" \
      ${variant_defines[@]+"${variant_defines[@]}"} \
      -D "rust_output=$out_dir" \
      -D rust_no_build \
      -main Main >/dev/null
    CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
    package_name="$(extract_package_name "$out_dir/Cargo.toml")"
    [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
    record_metric_inproc "$metric_id" "particles" "$profile" "haxe" \
      "$target_dir/release/$package_name" "$particles_inproc_runs" "$case_dir/inproc.out"
  done
done

log "particles pure rust baselines (idiomatic Copy struct, Rc object model)"
particles_pure_dir="$work_dir/particles/pure"
particles_pure_target="$particles_pure_dir/target"
write_pure_particles_crate "$particles_pure_dir"
CARGO_TARGET_DIR="$particles_pure_target" "$cargo_bin" build --manifest-path "$particles_pure_dir/Cargo.toml" --release -q
record_metric_inproc "particles_pure_rust" "particles" "pure" "pure_rust" \
  "$particles_pure_target/release/pure_particles" "$particles_inproc_runs" "$particles_pure_dir/inproc.out"
particles_rc_dir="$work_dir/particles/pure_rc"
particles_rc_target="$particles_rc_dir/target"
write_pure_particles_rc_crate "$particles_rc_dir"
CARGO_TARGET_DIR="$particles_rc_target" "$cargo_bin" build --manifest-path "$particles_rc_dir/Cargo.toml" --release -q
record_metric_inproc "particles_pure_rust_rc" "particles" "pure_rc" "pure_rust" \
  "$particles_rc_target/release/pure_particles_rc" "$particles_inproc_runs" "$particles_rc_dir/inproc.out"

# Strings (haxe_rust-j7q4): one binary per lane runs all ten cases. The binary also takes one case name
# for per-case timing (docs/perf-hxrt-overhead.md); the harness records the whole workload.
for profile in "${profiles[@]}"; do
  log "strings case ($profile)"
  case_dir="$work_dir/strings/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  # Expanded with ${array[@]+...} below: Bash 3.2 (macOS /bin/bash) rejects an empty array under set -u.
  profile_defines=()
  if [[ "$profile" == "metal" ]]; then
    profile_defines=(-D rust_metal_allow_fallback)
  fi
  "$haxe_bin" -cp "$root_dir/test/perf/strings" -lib reflaxe.rust \
    -D "reflaxe_rust_profile=$profile" \
    ${profile_defines[@]+"${profile_defines[@]}"} \
    -D "rust_output=$out_dir" \
    -D rust_no_build \
    -main Main >/dev/null
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_inproc "strings_haxe_${profile}" "strings" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$strings_inproc_runs" "$case_dir/inproc.out"
done

log "strings pure rust baseline"
strings_pure_dir="$work_dir/strings/pure"
strings_pure_target="$strings_pure_dir/target"
write_pure_strings_crate "$strings_pure_dir"
CARGO_TARGET_DIR="$strings_pure_target" "$cargo_bin" build --manifest-path "$strings_pure_dir/Cargo.toml" --release -q
record_metric_inproc "strings_pure_rust" "strings" "pure" "pure_rust" \
  "$strings_pure_target/release/pure_strings" "$strings_inproc_runs" "$strings_pure_dir/inproc.out"

for profile in "${profiles[@]}"; do
  log "chat case ($profile)"
  case_dir="$work_dir/chat/$profile"
  out_dir="$case_dir/out"
  target_dir="$case_dir/target"
  mkdir -p "$case_dir"
  (
    cd "$root_dir/examples/chat_loopback"
    "$haxe_bin" "compile.${profile}.ci.hxml" \
      -D "rust_output=$out_dir" \
      -D rust_no_build >/dev/null
  )
  CARGO_TARGET_DIR="$target_dir" "$cargo_bin" build --manifest-path "$out_dir/Cargo.toml" --release -q
  package_name="$(extract_package_name "$out_dir/Cargo.toml")"
  [[ -n "$package_name" ]] || fail "unable to parse package name in $(display_path "$out_dir/Cargo.toml")"
  record_metric_startup "chat_haxe_${profile}" "chat" "$profile" "haxe" \
    "$target_dir/release/$package_name" "$chat_iters" "$case_dir/startup.time"
done

haxe_version="$("$haxe_bin" -version 2>/dev/null | tr -d '\r' | head -n 1 || true)"
rustc_version="$(rustc --version 2>/dev/null | tr -d '\r' | head -n 1 || true)"

HXRT_PERF_METRICS_TSV="$metrics_tsv" \
HXRT_PERF_CURRENT_JSON="$current_json" \
HXRT_PERF_COMPARISON_JSON="$comparison_json" \
HXRT_PERF_SUMMARY_MD="$summary_md" \
HXRT_PERF_WARNINGS_TXT="$warnings_txt" \
HXRT_PERF_FAILURES_TXT="$failures_txt" \
HXRT_PERF_BASELINE_FILE="$baseline_file" \
HXRT_PERF_BASELINE_DISPLAY="$baseline_display" \
HXRT_PERF_UPDATE_BASELINE="$update_baseline" \
HXRT_PERF_GATE_MODE="$gate_mode" \
HXRT_PERF_SIZE_WARN_PCT="$size_warn_pct" \
HXRT_PERF_RUNTIME_WARN_PCT="$runtime_warn_pct" \
HXRT_PERF_PR_SIZE_FAIL_PCT="$pr_size_fail_pct" \
HXRT_PERF_PR_RUNTIME_FAIL_PCT="$pr_runtime_fail_pct" \
HXRT_PERF_PR_PORTABLE_METAL_ARRAY_MAX="$pr_portable_metal_array_max" \
HXRT_PERF_PR_PORTABLE_METAL_HOT_LOOP_INPROC_MAX="$pr_portable_metal_hot_loop_inproc_max" \
HXRT_PERF_PR_PORTABLE_METAL_BYTES_MAX="$pr_portable_metal_bytes_max" \
HXRT_PERF_PR_PORTABLE_METAL_JSON_MAX="$pr_portable_metal_json_max" \
HXRT_PERF_PR_PORTABLE_METAL_INT64_MAX="$pr_portable_metal_int64_max" \
HXRT_PERF_NIGHTLY_SIZE_FAIL_PCT="$nightly_size_fail_pct" \
HXRT_PERF_NIGHTLY_RUNTIME_FAIL_PCT="$nightly_runtime_fail_pct" \
HXRT_PERF_NIGHTLY_PORTABLE_METAL_ARRAY_MAX="$nightly_portable_metal_array_max" \
HXRT_PERF_NIGHTLY_PORTABLE_METAL_HOT_LOOP_INPROC_MAX="$nightly_portable_metal_hot_loop_inproc_max" \
HXRT_PERF_NIGHTLY_PORTABLE_METAL_BYTES_MAX="$nightly_portable_metal_bytes_max" \
HXRT_PERF_NIGHTLY_PORTABLE_METAL_JSON_MAX="$nightly_portable_metal_json_max" \
HXRT_PERF_NIGHTLY_PORTABLE_METAL_INT64_MAX="$nightly_portable_metal_int64_max" \
HXRT_PERF_PORTABLE_METAL_ARRAY_MAX="$portable_metal_array_max" \
HXRT_PERF_PORTABLE_METAL_HOT_LOOP_INPROC_MAX="$portable_metal_hot_loop_inproc_max" \
HXRT_PERF_PORTABLE_METAL_BYTES_MAX="$portable_metal_bytes_max" \
HXRT_PERF_PORTABLE_METAL_JSON_MAX="$portable_metal_json_max" \
HXRT_PERF_PORTABLE_METAL_INT64_MAX="$portable_metal_int64_max" \
HXRT_PERF_HELLO_ITERS="$hello_iters" \
HXRT_PERF_ARRAY_ITERS="$array_iters" \
HXRT_PERF_HOT_LOOP_ITERS="$hot_loop_iters" \
HXRT_PERF_HOT_LOOP_INPROC_RUNS="$hot_loop_inproc_runs" \
HXRT_PERF_HOT_LOOP_NO_HXRT_INPROC_RUNS="$hot_loop_no_hxrt_inproc_runs" \
HXRT_PERF_BYTES_INPROC_RUNS="$bytes_inproc_runs" \
HXRT_PERF_JSON_INPROC_RUNS="$json_inproc_runs" \
HXRT_PERF_INT64_INPROC_RUNS="$int64_inproc_runs" \
HXRT_PERF_PARTICLES_INPROC_RUNS="$particles_inproc_runs" \
HXRT_PERF_STRINGS_INPROC_RUNS="$strings_inproc_runs" \
HXRT_PERF_CHAT_ITERS="$chat_iters" \
HXRT_PERF_HAXE_VERSION="$haxe_version" \
HXRT_PERF_RUSTC_VERSION="$rustc_version" \
node <<'NODE'
const fs = require("fs");
const path = require("path");

const metricsPath = process.env.HXRT_PERF_METRICS_TSV;
const currentJsonPath = process.env.HXRT_PERF_CURRENT_JSON;
const comparisonJsonPath = process.env.HXRT_PERF_COMPARISON_JSON;
const summaryPath = process.env.HXRT_PERF_SUMMARY_MD;
const warningsPath = process.env.HXRT_PERF_WARNINGS_TXT;
const failuresPath = process.env.HXRT_PERF_FAILURES_TXT;
const baselinePath = process.env.HXRT_PERF_BASELINE_FILE;
const baselineDisplay = process.env.HXRT_PERF_BASELINE_DISPLAY || baselinePath;
const updateBaseline = process.env.HXRT_PERF_UPDATE_BASELINE === "1";
const gateMode = process.env.HXRT_PERF_GATE_MODE || "soft";
const sizeWarnPct = Number(process.env.HXRT_PERF_SIZE_WARN_PCT || "5");
const runtimeWarnPct = Number(process.env.HXRT_PERF_RUNTIME_WARN_PCT || "10");
const prSizeFailPct = Number(process.env.HXRT_PERF_PR_SIZE_FAIL_PCT || "20");
const prRuntimeFailPct = Number(process.env.HXRT_PERF_PR_RUNTIME_FAIL_PCT || "25");
const prPortableMetalArrayMax = Number(process.env.HXRT_PERF_PR_PORTABLE_METAL_ARRAY_MAX || "1.20");
const prPortableMetalHotLoopInprocMax = Number(process.env.HXRT_PERF_PR_PORTABLE_METAL_HOT_LOOP_INPROC_MAX || "1.10");
const prPortableMetalBytesMax = Number(process.env.HXRT_PERF_PR_PORTABLE_METAL_BYTES_MAX || "1.20");
const prPortableMetalJsonMax = Number(process.env.HXRT_PERF_PR_PORTABLE_METAL_JSON_MAX || "1.25");
const prPortableMetalInt64Max = Number(process.env.HXRT_PERF_PR_PORTABLE_METAL_INT64_MAX || "1.20");
const nightlySizeFailPct = Number(process.env.HXRT_PERF_NIGHTLY_SIZE_FAIL_PCT || "8");
const nightlyRuntimeFailPct = Number(process.env.HXRT_PERF_NIGHTLY_RUNTIME_FAIL_PCT || "15");
const nightlyPortableMetalArrayMax = Number(process.env.HXRT_PERF_NIGHTLY_PORTABLE_METAL_ARRAY_MAX || "1.08");
const nightlyPortableMetalHotLoopInprocMax = Number(process.env.HXRT_PERF_NIGHTLY_PORTABLE_METAL_HOT_LOOP_INPROC_MAX || "1.08");
const nightlyPortableMetalBytesMax = Number(process.env.HXRT_PERF_NIGHTLY_PORTABLE_METAL_BYTES_MAX || "1.08");
const nightlyPortableMetalJsonMax = Number(process.env.HXRT_PERF_NIGHTLY_PORTABLE_METAL_JSON_MAX || "1.12");
const nightlyPortableMetalInt64Max = Number(process.env.HXRT_PERF_NIGHTLY_PORTABLE_METAL_INT64_MAX || "1.08");
const helloIters = Number(process.env.HXRT_PERF_HELLO_ITERS || "300");
const arrayIters = Number(process.env.HXRT_PERF_ARRAY_ITERS || "300");
const hotLoopIters = Number(process.env.HXRT_PERF_HOT_LOOP_ITERS || "300");
const hotLoopInprocRuns = Number(process.env.HXRT_PERF_HOT_LOOP_INPROC_RUNS || "20");
const hotLoopNoHxrtInprocRuns = Number(process.env.HXRT_PERF_HOT_LOOP_NO_HXRT_INPROC_RUNS || "20");
const bytesInprocRuns = Number(process.env.HXRT_PERF_BYTES_INPROC_RUNS || "60");
const jsonInprocRuns = Number(process.env.HXRT_PERF_JSON_INPROC_RUNS || "60");
const int64InprocRuns = Number(process.env.HXRT_PERF_INT64_INPROC_RUNS || "20");
const particlesInprocRuns = Number(process.env.HXRT_PERF_PARTICLES_INPROC_RUNS || "15");
const stringsInprocRuns = Number(process.env.HXRT_PERF_STRINGS_INPROC_RUNS || "15");
const chatIters = Number(process.env.HXRT_PERF_CHAT_ITERS || "40");
const portableMetalArrayMax = Number(process.env.HXRT_PERF_PORTABLE_METAL_ARRAY_MAX || "1.08");
const portableMetalHotLoopInprocMax = Number(process.env.HXRT_PERF_PORTABLE_METAL_HOT_LOOP_INPROC_MAX || "1.05");
const portableMetalBytesMax = Number(process.env.HXRT_PERF_PORTABLE_METAL_BYTES_MAX || "1.08");
const portableMetalJsonMax = Number(process.env.HXRT_PERF_PORTABLE_METAL_JSON_MAX || "1.12");
const portableMetalInt64Max = Number(process.env.HXRT_PERF_PORTABLE_METAL_INT64_MAX || "1.08");
const haxeVersion = process.env.HXRT_PERF_HAXE_VERSION || "";
const rustcVersion = process.env.HXRT_PERF_RUSTC_VERSION || "";

if (!["soft", "pr", "nightly"].includes(gateMode)) {
  throw new Error(`Invalid HXRT_PERF_GATE_MODE: ${gateMode}`);
}

const profiles = ["portable", "metal"];

function parseMetrics(tsvPath) {
  const raw = fs.readFileSync(tsvPath, "utf8").trim();
  const lines = raw.split(/\r?\n/);
  const header = lines.shift();
  const cols = header.split("\t");
  return lines
    .filter((line) => line.trim().length > 0)
    .map((line) => {
      const fields = line.split("\t");
      const entry = {};
      cols.forEach((col, index) => {
        entry[col] = fields[index] ?? "";
      });
      return {
        id: entry.id,
        case: entry.case,
        profile: entry.profile,
        kind: entry.kind,
        binary_bytes: Number(entry.binary_bytes),
        stripped_bytes: Number(entry.stripped_bytes),
        runtime_mode: entry.runtime_mode,
        runtime_metric_ms: Number(entry.runtime_metric_ms || entry.runtime_avg_ms),
        runtime_mean_ms: Number(entry.runtime_mean_ms || entry.runtime_avg_ms),
        runtime_median_ms: Number(entry.runtime_median_ms || entry.runtime_avg_ms),
        runtime_mad_ms: Number(entry.runtime_mad_ms || "0"),
        runtime_iterations: Number(entry.runtime_iterations),
      };
    });
}

const metrics = parseMetrics(metricsPath);
const byId = Object.fromEntries(metrics.map((metric) => [metric.id, metric]));

function requireMetric(id) {
  const found = byId[id];
  if (!found) {
    throw new Error(`Missing metric: ${id}`);
  }
  return found;
}

function ratio(current, base) {
  if (base === 0) {
    return 0;
  }
  return current / base;
}

function buildCaseOverhead(caseName, selectedProfiles = profiles) {
  const pure = requireMetric(`${caseName}_pure_rust`);
  const out = {};
  for (const profile of selectedProfiles) {
    const metric = requireMetric(`${caseName}_haxe_${profile}`);
    out[profile] = {
      binaryRatio: ratio(metric.binary_bytes, pure.binary_bytes),
      strippedRatio: ratio(metric.stripped_bytes, pure.stripped_bytes),
      runtimeRatio: ratio(metric.runtime_metric_ms, pure.runtime_metric_ms),
    };
  }
  return out;
}

const helloOverheadRatios = buildCaseOverhead("hello");
const arrayOverheadRatios = buildCaseOverhead("array");
const hotLoopOverheadRatios = buildCaseOverhead("hot_loop");
const hotLoopInprocOverheadRatios = buildCaseOverhead("hot_loop_inproc");
const hotLoopNoHxrtOverheadRatios = buildCaseOverhead("hot_loop_no_hxrt", ["metal"]);
const bytesOverheadRatios = buildCaseOverhead("bytes");
const jsonOverheadRatios = buildCaseOverhead("json");
const jsonSchemaValidateOverheadRatios = buildCaseOverhead("json_schema_validate");
const int64OverheadRatios = buildCaseOverhead("int64");
// Particles compare the `@:rustStruct` lane with idiomatic Rust Copy structs (buildCaseOverhead), and the
// ordinary-class lane (reference semantics) with a fair handwritten Rc<RefCell> object model.
const particlesOverheadRatios = buildCaseOverhead("particles");
const particlesPureRc = requireMetric("particles_pure_rust_rc");
const particlesRcModelRatios = Object.fromEntries(profiles.map((profile) => {
  const metric = requireMetric(`particles_class_haxe_${profile}`);
  return [profile, {
    binaryRatio: ratio(metric.binary_bytes, particlesPureRc.binary_bytes),
    strippedRatio: ratio(metric.stripped_bytes, particlesPureRc.stripped_bytes),
    runtimeRatio: ratio(metric.runtime_metric_ms, particlesPureRc.runtime_metric_ms),
  }];
}));
// Strings (haxe_rust-j7q4) compare all ten string cases with idiomatic handwritten Rust.
const stringsOverheadRatios = buildCaseOverhead("strings");

const chatMetrics = Object.fromEntries(
  profiles.map((profile) => [profile, requireMetric(`chat_haxe_${profile}`)])
);
const chatMin = {
  binary_bytes: Math.min(...profiles.map((profile) => chatMetrics[profile].binary_bytes)),
  stripped_bytes: Math.min(...profiles.map((profile) => chatMetrics[profile].stripped_bytes)),
  runtime_metric_ms: Math.min(...profiles.map((profile) => chatMetrics[profile].runtime_metric_ms)),
};
const chatRelativeToMin = {};
for (const profile of profiles) {
  const metric = chatMetrics[profile];
  chatRelativeToMin[profile] = {
    binaryRatio: ratio(metric.binary_bytes, chatMin.binary_bytes),
    strippedRatio: ratio(metric.stripped_bytes, chatMin.stripped_bytes),
    runtimeRatio: ratio(metric.runtime_metric_ms, chatMin.runtime_metric_ms),
  };
}

function metricRuntimeStats(id) {
  const metric = requireMetric(id);
  return {
    mode: metric.runtime_mode,
    metricMs: metric.runtime_metric_ms,
    meanMs: metric.runtime_mean_ms,
    medianMs: metric.runtime_median_ms,
    madMs: metric.runtime_mad_ms,
    iterations: metric.runtime_iterations,
  };
}

const runtimeStats = {
  hotLoopInproc: {
    portable: metricRuntimeStats("hot_loop_inproc_haxe_portable"),
    metal: metricRuntimeStats("hot_loop_inproc_haxe_metal"),
    pure: metricRuntimeStats("hot_loop_inproc_pure_rust"),
  },
  hotLoopNoHxrt: {
    metal: metricRuntimeStats("hot_loop_no_hxrt_haxe_metal"),
    pure: metricRuntimeStats("hot_loop_no_hxrt_pure_rust"),
  },
  bytes: {
    portable: metricRuntimeStats("bytes_haxe_portable"),
    metal: metricRuntimeStats("bytes_haxe_metal"),
    pure: metricRuntimeStats("bytes_pure_rust"),
  },
  json: {
    portable: metricRuntimeStats("json_haxe_portable"),
    metal: metricRuntimeStats("json_haxe_metal"),
    pure: metricRuntimeStats("json_pure_rust"),
  },
  jsonSchemaValidate: {
    portable: metricRuntimeStats("json_schema_validate_haxe_portable"),
    metal: metricRuntimeStats("json_schema_validate_haxe_metal"),
    pure: metricRuntimeStats("json_schema_validate_pure_rust"),
  },
  int64: {
    portable: metricRuntimeStats("int64_haxe_portable"),
    metal: metricRuntimeStats("int64_haxe_metal"),
    pure: metricRuntimeStats("int64_pure_rust"),
  },
  particles: {
    portable: metricRuntimeStats("particles_haxe_portable"),
    metal: metricRuntimeStats("particles_haxe_metal"),
    pure: metricRuntimeStats("particles_pure_rust"),
    classPortable: metricRuntimeStats("particles_class_haxe_portable"),
    classMetal: metricRuntimeStats("particles_class_haxe_metal"),
    pureRc: metricRuntimeStats("particles_pure_rust_rc"),
  },
  strings: {
    portable: metricRuntimeStats("strings_haxe_portable"),
    metal: metricRuntimeStats("strings_haxe_metal"),
    pure: metricRuntimeStats("strings_pure_rust"),
  },
};

const arrayPortable = requireMetric("array_haxe_portable");
const arrayMetal = requireMetric("array_haxe_metal");
const hotLoopInprocPortable = requireMetric("hot_loop_inproc_haxe_portable");
const hotLoopInprocMetal = requireMetric("hot_loop_inproc_haxe_metal");
const bytesPortable = requireMetric("bytes_haxe_portable");
const bytesMetal = requireMetric("bytes_haxe_metal");
const jsonPortable = requireMetric("json_haxe_portable");
const jsonMetal = requireMetric("json_haxe_metal");
const jsonSchemaValidatePortable = requireMetric("json_schema_validate_haxe_portable");
const jsonSchemaValidateMetal = requireMetric("json_schema_validate_haxe_metal");
const int64Portable = requireMetric("int64_haxe_portable");
const int64Metal = requireMetric("int64_haxe_metal");
const portableVsMetalConvergence = {
  array: {
    binaryRatio: ratio(arrayPortable.binary_bytes, arrayMetal.binary_bytes),
    strippedRatio: ratio(arrayPortable.stripped_bytes, arrayMetal.stripped_bytes),
    runtimeRatio: ratio(arrayPortable.runtime_metric_ms, arrayMetal.runtime_metric_ms),
  },
  hotLoopInproc: {
    binaryRatio: ratio(hotLoopInprocPortable.binary_bytes, hotLoopInprocMetal.binary_bytes),
    strippedRatio: ratio(hotLoopInprocPortable.stripped_bytes, hotLoopInprocMetal.stripped_bytes),
    runtimeRatio: ratio(hotLoopInprocPortable.runtime_metric_ms, hotLoopInprocMetal.runtime_metric_ms),
  },
  bytes: {
    binaryRatio: ratio(bytesPortable.binary_bytes, bytesMetal.binary_bytes),
    strippedRatio: ratio(bytesPortable.stripped_bytes, bytesMetal.stripped_bytes),
    runtimeRatio: ratio(bytesPortable.runtime_metric_ms, bytesMetal.runtime_metric_ms),
  },
  json: {
    binaryRatio: ratio(jsonPortable.binary_bytes, jsonMetal.binary_bytes),
    strippedRatio: ratio(jsonPortable.stripped_bytes, jsonMetal.stripped_bytes),
    runtimeRatio: ratio(jsonPortable.runtime_metric_ms, jsonMetal.runtime_metric_ms),
  },
  jsonSchemaValidate: {
    binaryRatio: ratio(jsonSchemaValidatePortable.binary_bytes, jsonSchemaValidateMetal.binary_bytes),
    strippedRatio: ratio(jsonSchemaValidatePortable.stripped_bytes, jsonSchemaValidateMetal.stripped_bytes),
    runtimeRatio: ratio(jsonSchemaValidatePortable.runtime_metric_ms, jsonSchemaValidateMetal.runtime_metric_ms),
  },
  int64: {
    binaryRatio: ratio(int64Portable.binary_bytes, int64Metal.binary_bytes),
    strippedRatio: ratio(int64Portable.stripped_bytes, int64Metal.stripped_bytes),
    runtimeRatio: ratio(int64Portable.runtime_metric_ms, int64Metal.runtime_metric_ms),
  },
};

const current = {
  schemaVersion: 1,
  generatedAt: new Date().toISOString(),
  toolchain: {
    haxe: haxeVersion,
    rustc: rustcVersion,
  },
  protocol: {
    hotLoopWorkload: "opaque-input-checksum-v1",
    inprocTimingScope: "whole_process_including_startup_and_output",
    runtimeRatioBasis: "runtime_metric_ms",
    startupRuntimeMetric: "mean_ms",
    inprocRuntimeMetric: "median_ms",
    inprocDispersion: "mad_ms",
  },
  thresholds: {
    sizeWarnPct,
    runtimeWarnPct,
    portableMetalArrayMax,
    portableMetalHotLoopInprocMax,
  },
  runtimeLoops: {
    hello: helloIters,
    array: arrayIters,
    hot_loop: hotLoopIters,
    hot_loop_inproc: hotLoopInprocRuns,
    hot_loop_no_hxrt: hotLoopNoHxrtInprocRuns,
    bytes: bytesInprocRuns,
    json: jsonInprocRuns,
    json_schema_validate: jsonInprocRuns,
    int64: int64InprocRuns,
    particles: particlesInprocRuns,
    strings: stringsInprocRuns,
    chat: chatIters,
  },
  runtimeStats,
  metrics,
  derived: {
    helloOverheadRatios,
    arrayOverheadRatios,
    hotLoopOverheadRatios,
    hotLoopInprocOverheadRatios,
    hotLoopNoHxrtOverheadRatios,
    bytesOverheadRatios,
    jsonOverheadRatios,
    jsonSchemaValidateOverheadRatios,
    int64OverheadRatios,
    particlesOverheadRatios,
    particlesRcModelRatios,
    stringsOverheadRatios,
    chatRelativeToMin,
    portableVsMetalConvergence,
  },
};

fs.mkdirSync(path.dirname(currentJsonPath), { recursive: true });
fs.writeFileSync(currentJsonPath, `${JSON.stringify(current, null, 2)}\n`);

const baselinePayload = {
  schemaVersion: 1,
  generatedAt: current.generatedAt,
  protocol: current.protocol,
  thresholds: current.thresholds,
  runtimeLoops: current.runtimeLoops,
  derivedBaseline: current.derived,
};

if (updateBaseline) {
  fs.mkdirSync(path.dirname(baselinePath), { recursive: true });
  fs.writeFileSync(baselinePath, `${JSON.stringify(baselinePayload, null, 2)}\n`);
}

const warnings = [];
const hardFailures = [];
const activeGate = gateMode === "pr"
  ? {
      label: "pr",
      sizeFailPct: prSizeFailPct,
      runtimeFailPct: prRuntimeFailPct,
      portableMetalArrayMax: prPortableMetalArrayMax,
      portableMetalHotLoopInprocMax: prPortableMetalHotLoopInprocMax,
      portableMetalBytesMax: prPortableMetalBytesMax,
      portableMetalJsonMax: prPortableMetalJsonMax,
      portableMetalInt64Max: prPortableMetalInt64Max,
    }
  : gateMode === "nightly"
  ? {
      label: "nightly",
      sizeFailPct: nightlySizeFailPct,
      runtimeFailPct: nightlyRuntimeFailPct,
      portableMetalArrayMax: nightlyPortableMetalArrayMax,
      portableMetalHotLoopInprocMax: nightlyPortableMetalHotLoopInprocMax,
      portableMetalBytesMax: nightlyPortableMetalBytesMax,
      portableMetalJsonMax: nightlyPortableMetalJsonMax,
      portableMetalInt64Max: nightlyPortableMetalInt64Max,
    }
  : null;

function compareGroup(groupLabel, currentGroup, baselineGroup, opts) {
  const sink = opts?.sink ?? warnings;
  const sizePct = Number.isFinite(opts?.sizePct) ? Number(opts.sizePct) : sizeWarnPct;
  const runtimePct = Number.isFinite(opts?.runtimePct) ? Number(opts.runtimePct) : runtimeWarnPct;
  if (!baselineGroup) {
    sink.push(`${groupLabel}: missing baseline group`);
    return;
  }

  const includeRuntime = opts?.includeRuntime ?? true;
  const runtimeProfiles = Array.isArray(opts?.runtimeProfiles) ? new Set(opts.runtimeProfiles) : null;
  const specs = [
    { key: "binaryRatio", label: "binary ratio", warnPct: sizePct },
    { key: "strippedRatio", label: "stripped ratio", warnPct: sizePct },
  ];
  if (includeRuntime) {
    specs.push({ key: "runtimeRatio", label: "runtime ratio", warnPct: runtimePct });
  }

  function orderedProfilesForGroup() {
    const out = [];
    for (const profile of profiles) {
      if (currentGroup && currentGroup[profile]) {
        out.push(profile);
      }
    }
    for (const key of Object.keys(currentGroup || {})) {
      if (!out.includes(key)) {
        out.push(key);
      }
    }
    return out;
  }

  for (const profile of orderedProfilesForGroup()) {
    const currentProfile = currentGroup[profile];
    const baselineProfile = baselineGroup[profile];
    if (!currentProfile || !baselineProfile) {
      sink.push(`${groupLabel}.${profile}: missing data in current/baseline`);
      continue;
    }

    for (const spec of specs) {
      const currentValue = Number(currentProfile[spec.key]);
      const baselineValue = Number(baselineProfile[spec.key]);
      if (spec.key === "runtimeRatio" && runtimeProfiles !== null && !runtimeProfiles.has(profile)) {
        continue;
      }
      if (!Number.isFinite(currentValue) || !Number.isFinite(baselineValue) || baselineValue <= 0) {
        continue;
      }
      const maxAllowed = baselineValue * (1 + spec.warnPct / 100);
      if (currentValue > maxAllowed) {
        const increasePct = ((currentValue / baselineValue) - 1) * 100;
        sink.push(
          `${groupLabel}.${profile}.${spec.label} +${increasePct.toFixed(2)}% ` +
            `(current=${currentValue.toFixed(6)}, baseline=${baselineValue.toFixed(6)}, budget=+${spec.warnPct.toFixed(2)}%)`
        );
      }
    }
  }
}

function compareOptionalBaselineGroup(groupLabel, currentGroup, baselineGroup, opts) {
  if (baselineGroup) {
    compareGroup(groupLabel, currentGroup, baselineGroup, opts);
  } else if (!updateBaseline) {
    const sink = opts?.missingSink ?? opts?.sink ?? warnings;
    sink.push(`${groupLabel}: waiting for baseline group; run npm run test:perf:hxrt:update-baseline to activate regression comparison`);
  }
}

let baselineLoaded = null;
let hotLoopBaselineCompatible = updateBaseline ? true : null;
if (!updateBaseline) {
  if (!fs.existsSync(baselinePath)) {
    warnings.push(`baseline file not found: ${baselineDisplay}`);
    if (activeGate != null) {
      hardFailures.push(`${activeGate.label}.baseline_missing: ${baselineDisplay}`);
    }
  } else {
    baselineLoaded = JSON.parse(fs.readFileSync(baselinePath, "utf8"));
    hotLoopBaselineCompatible = baselineLoaded.protocol?.hotLoopWorkload === current.protocol.hotLoopWorkload
      && baselineLoaded.protocol?.inprocTimingScope === current.protocol.inprocTimingScope;
    if (!hotLoopBaselineCompatible) {
      const mismatch = "hot_loop_protocol_mismatch: historical hot-loop ratios are not comparable to "
        + `${current.protocol.hotLoopWorkload} / ${current.protocol.inprocTimingScope}; collect and review a matching baseline`;
      warnings.push(mismatch);
      if (activeGate != null) hardFailures.push(`${activeGate.label}.${mismatch}`);
    }
    const baselineDerived = baselineLoaded.derivedBaseline || {};
    compareGroup("hello_overhead", current.derived.helloOverheadRatios, baselineDerived.helloOverheadRatios, { includeRuntime: false });
    compareGroup("array_overhead", current.derived.arrayOverheadRatios, baselineDerived.arrayOverheadRatios, { includeRuntime: false });
    compareGroup("hot_loop_overhead", current.derived.hotLoopOverheadRatios, baselineDerived.hotLoopOverheadRatios, {
      includeRuntime: false,
    });
    if (hotLoopBaselineCompatible) {
      compareGroup("hot_loop_inproc_overhead", current.derived.hotLoopInprocOverheadRatios, baselineDerived.hotLoopInprocOverheadRatios, {
        includeRuntime: true,
        runtimeProfiles: ["metal"],
      });
      compareGroup("hot_loop_no_hxrt_overhead", current.derived.hotLoopNoHxrtOverheadRatios, baselineDerived.hotLoopNoHxrtOverheadRatios, {
        includeRuntime: true,
        runtimeProfiles: ["metal"],
      });
    }
    compareGroup("bytes_overhead", current.derived.bytesOverheadRatios, baselineDerived.bytesOverheadRatios, {
      includeRuntime: true,
      runtimeProfiles: ["metal"],
    });
    compareGroup("json_overhead", current.derived.jsonOverheadRatios, baselineDerived.jsonOverheadRatios, {
      includeRuntime: true,
      runtimeProfiles: ["metal"],
    });
    compareOptionalBaselineGroup("json_schema_validate_overhead", current.derived.jsonSchemaValidateOverheadRatios, baselineDerived.jsonSchemaValidateOverheadRatios, {
      includeRuntime: true,
      runtimeProfiles: ["metal"],
    });
    compareGroup("int64_overhead", current.derived.int64OverheadRatios, baselineDerived.int64OverheadRatios, {
      includeRuntime: true,
      runtimeProfiles: ["metal"],
    });
    // Particles (haxe_rust-jdio) are report-only until a reviewed baseline exists: warnings, never a gate.
    compareOptionalBaselineGroup("particles_overhead", current.derived.particlesOverheadRatios, baselineDerived.particlesOverheadRatios, {
      includeRuntime: true,
    });
    // Strings (haxe_rust-j7q4) are report-only on the same terms.
    compareOptionalBaselineGroup("strings_overhead", current.derived.stringsOverheadRatios, baselineDerived.stringsOverheadRatios, {
      includeRuntime: true,
    });
    compareGroup("chat_relative", current.derived.chatRelativeToMin, baselineDerived.chatRelativeToMin, { includeRuntime: true });

    if (activeGate != null) {
      compareGroup("hello_overhead", current.derived.helloOverheadRatios, baselineDerived.helloOverheadRatios, {
        includeRuntime: false,
        sizePct: activeGate.sizeFailPct,
        runtimePct: activeGate.runtimeFailPct,
        sink: hardFailures,
      });
      compareGroup("array_overhead", current.derived.arrayOverheadRatios, baselineDerived.arrayOverheadRatios, {
        includeRuntime: false,
        sizePct: activeGate.sizeFailPct,
        runtimePct: activeGate.runtimeFailPct,
        sink: hardFailures,
      });
      compareGroup("hot_loop_overhead", current.derived.hotLoopOverheadRatios, baselineDerived.hotLoopOverheadRatios, {
        includeRuntime: false,
        sizePct: activeGate.sizeFailPct,
        runtimePct: activeGate.runtimeFailPct,
        sink: hardFailures,
      });
      if (hotLoopBaselineCompatible) {
        compareGroup("hot_loop_inproc_overhead", current.derived.hotLoopInprocOverheadRatios, baselineDerived.hotLoopInprocOverheadRatios, {
          includeRuntime: true,
          runtimeProfiles: ["metal"],
          sizePct: activeGate.sizeFailPct,
          runtimePct: activeGate.runtimeFailPct,
          sink: hardFailures,
        });
        compareGroup("hot_loop_no_hxrt_overhead", current.derived.hotLoopNoHxrtOverheadRatios, baselineDerived.hotLoopNoHxrtOverheadRatios, {
          includeRuntime: true,
          runtimeProfiles: ["metal"],
          sizePct: activeGate.sizeFailPct,
          runtimePct: activeGate.runtimeFailPct,
          sink: hardFailures,
        });
      }
      // bytes tracks a real stdlib-heavy hot path, but its runtime ratios are too
      // scheduler/cache-sensitive to be release blockers on shared runners. Keep runtime in the
      // warning stream and artifacts; hard-gate bytes size only.
      compareGroup("bytes_overhead", current.derived.bytesOverheadRatios, baselineDerived.bytesOverheadRatios, {
        includeRuntime: false,
        sizePct: activeGate.sizeFailPct,
        runtimePct: activeGate.runtimeFailPct,
        sink: hardFailures,
      });
      compareGroup("json_overhead", current.derived.jsonOverheadRatios, baselineDerived.jsonOverheadRatios, {
        includeRuntime: true,
        runtimeProfiles: ["metal"],
        sizePct: activeGate.sizeFailPct,
        runtimePct: activeGate.runtimeFailPct,
        sink: hardFailures,
      });
      compareOptionalBaselineGroup("json_schema_validate_overhead", current.derived.jsonSchemaValidateOverheadRatios, baselineDerived.jsonSchemaValidateOverheadRatios, {
        includeRuntime: true,
        runtimeProfiles: ["metal"],
        sizePct: activeGate.sizeFailPct,
        runtimePct: activeGate.runtimeFailPct,
        sink: hardFailures,
        missingSink: warnings,
      });
    }
  }
}

const convergenceChecks = {
  arrayRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.array.runtimeRatio),
    max: portableMetalArrayMax,
  },
  hotLoopInprocRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.hotLoopInproc.runtimeRatio),
    max: portableMetalHotLoopInprocMax,
  },
  bytesRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.bytes.runtimeRatio),
    max: portableMetalBytesMax,
  },
  jsonRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.json.runtimeRatio),
    max: portableMetalJsonMax,
  },
  jsonSchemaValidateRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.jsonSchemaValidate.runtimeRatio),
    max: portableMetalJsonMax,
  },
  int64RuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.int64.runtimeRatio),
    max: portableMetalInt64Max,
  },
};

for (const [key, check] of Object.entries(convergenceChecks)) {
  check.pass = Number.isFinite(check.ratio) && Number.isFinite(check.max) && check.ratio <= check.max;
  if (!updateBaseline && !check.pass) {
    warnings.push(
      `portable_vs_metal.${key} ratio=${check.ratio.toFixed(6)} exceeds target=${check.max.toFixed(6)}`
    );
  }
}

const gateConvergenceChecks = activeGate == null ? {} : {
  arrayRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.array.runtimeRatio),
    max: activeGate.portableMetalArrayMax,
  },
  hotLoopInprocRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.hotLoopInproc.runtimeRatio),
    max: activeGate.portableMetalHotLoopInprocMax,
  },
  bytesRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.bytes.runtimeRatio),
    max: activeGate.portableMetalBytesMax,
    hardGate: false,
  },
  jsonRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.json.runtimeRatio),
    max: activeGate.portableMetalJsonMax,
  },
  jsonSchemaValidateRuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.jsonSchemaValidate.runtimeRatio),
    max: activeGate.portableMetalJsonMax,
  },
  int64RuntimePortableVsMetal: {
    ratio: Number(current.derived.portableVsMetalConvergence.int64.runtimeRatio),
    max: activeGate.portableMetalInt64Max,
  },
};

for (const [key, check] of Object.entries(gateConvergenceChecks)) {
  check.pass = Number.isFinite(check.ratio) && Number.isFinite(check.max) && check.ratio <= check.max;
  if (!updateBaseline && !check.pass && check.hardGate !== false) {
    hardFailures.push(
      `${activeGate.label}.portable_vs_metal.${key} ratio=${check.ratio.toFixed(6)} exceeds target=${check.max.toFixed(6)}`
    );
  }
}

const gateThresholds = activeGate == null
  ? null
  : {
      sizeFailPct: activeGate.sizeFailPct,
      runtimeFailPct: activeGate.runtimeFailPct,
      portableMetalArrayMax: activeGate.portableMetalArrayMax,
      portableMetalHotLoopInprocMax: activeGate.portableMetalHotLoopInprocMax,
      portableMetalBytesMax: activeGate.portableMetalBytesMax,
      portableMetalJsonMax: activeGate.portableMetalJsonMax,
      portableMetalInt64Max: activeGate.portableMetalInt64Max,
    };

const comparison = {
  schemaVersion: 1,
  generatedAt: current.generatedAt,
  mode: updateBaseline ? "update-baseline" : "compare",
  gateMode,
  gateEnabled: !updateBaseline && activeGate != null,
  gateThresholds,
  baselinePath: baselineDisplay,
  baselineAvailable: baselineLoaded != null || updateBaseline,
  hotLoopBaselineCompatible,
  convergenceChecks,
  gateConvergenceChecks,
  failureCount: hardFailures.length,
  failures: hardFailures,
  warningCount: warnings.length,
  warnings,
};
fs.writeFileSync(comparisonJsonPath, `${JSON.stringify(comparison, null, 2)}\n`);
fs.writeFileSync(
  warningsPath,
  warnings.length > 0 ? `${warnings.join("\n")}\n` : ""
);
fs.writeFileSync(
  failuresPath,
  hardFailures.length > 0 ? `${hardFailures.join("\n")}\n` : ""
);

function formatRatio(v) {
  return Number(v).toFixed(3);
}

function ratioTable(title, ratioGroup) {
  function orderedProfilesForTable() {
    const out = [];
    for (const profile of profiles) {
      if (ratioGroup[profile]) {
        out.push(profile);
      }
    }
    for (const profile of Object.keys(ratioGroup)) {
      if (!out.includes(profile)) {
        out.push(profile);
      }
    }
    return out;
  }

  const lines = [];
  lines.push(`### ${title}`);
  lines.push("| Profile | Binary x | Stripped x | Runtime x |");
  lines.push("| --- | ---: | ---: | ---: |");
  for (const profile of orderedProfilesForTable()) {
    const row = ratioGroup[profile];
    lines.push(
      `| ${profile} | ${formatRatio(row.binaryRatio)} | ${formatRatio(row.strippedRatio)} | ${formatRatio(row.runtimeRatio)} |`
    );
  }
  lines.push("");
  return lines.join("\n");
}

const summaryLines = [];
summaryLines.push("## HXRT Overhead Benchmarks");
summaryLines.push("");
summaryLines.push(`- Mode: \`${comparison.mode}\``);
summaryLines.push(`- Gate mode: \`${gateMode}\``);
summaryLines.push(`- Gate enabled: \`${comparison.gateEnabled ? "yes" : "no"}\``);
summaryLines.push(`- Size budget: \`+${sizeWarnPct}%\``);
summaryLines.push(`- Runtime budget: \`+${runtimeWarnPct}%\``);
summaryLines.push(`- Runtime ratio basis: \`${current.protocol.inprocRuntimeMetric}\` for inproc, \`${current.protocol.startupRuntimeMetric}\` for startup`);
if (gateThresholds != null) {
  summaryLines.push(
    `- Gate fail budget: size=+${gateThresholds.sizeFailPct}% runtime=+${gateThresholds.runtimeFailPct}%`
  );
  summaryLines.push(
    `- Gate portable/metal convergence caps: array<=${gateThresholds.portableMetalArrayMax.toFixed(3)}x, ` +
      `hot_loop_inproc<=${gateThresholds.portableMetalHotLoopInprocMax.toFixed(3)}x, ` +
      `bytes<=${gateThresholds.portableMetalBytesMax.toFixed(3)}x, ` +
      `json/json_schema_validate<=${gateThresholds.portableMetalJsonMax.toFixed(3)}x, ` +
      `int64<=${gateThresholds.portableMetalInt64Max.toFixed(3)}x`
  );
}
summaryLines.push(
  `- Runtime loops: hello=${helloIters}, array=${arrayIters}, hot_loop=${hotLoopIters}, hot_loop_inproc=${hotLoopInprocRuns}, hot_loop_no_hxrt=${hotLoopNoHxrtInprocRuns}, bytes=${bytesInprocRuns}, json=${jsonInprocRuns}, json_schema_validate=${jsonInprocRuns}, int64=${int64InprocRuns}, chat=${chatIters}`
);
if (haxeVersion.length > 0 || rustcVersion.length > 0) {
  summaryLines.push(`- Toolchain: ${haxeVersion || "haxe:unknown"} | ${rustcVersion || "rustc:unknown"}`);
}
summaryLines.push("");
summaryLines.push(ratioTable("Hello Overhead (x vs pure Rust hello; startup-weighted)", current.derived.helloOverheadRatios));
summaryLines.push(ratioTable("Array Overhead (x vs pure Rust array loop; startup-weighted)", current.derived.arrayOverheadRatios));
summaryLines.push(ratioTable("Hot Loop Overhead (x vs pure Rust hot loop case; startup-weighted)", current.derived.hotLoopOverheadRatios));
summaryLines.push(ratioTable("Hot Loop Process-Batch Overhead (x vs pure Rust hot loop process-batch throughput)", current.derived.hotLoopInprocOverheadRatios));
summaryLines.push(ratioTable("Hot Loop No-HXRT Overhead (x vs pure Rust process-batch hot loop throughput; metal + rust_no_hxrt)", current.derived.hotLoopNoHxrtOverheadRatios));
summaryLines.push(ratioTable("Bytes Overhead (x vs pure Rust bytes microbench throughput)", current.derived.bytesOverheadRatios));
summaryLines.push(ratioTable("JSON Overhead (x vs pure Rust json microbench throughput)", current.derived.jsonOverheadRatios));
summaryLines.push(ratioTable("JSON Schema Validate Overhead (x vs pure Rust parseValue/schema-validation throughput)", current.derived.jsonSchemaValidateOverheadRatios));
summaryLines.push(ratioTable("Int64 Overhead (x vs pure Rust int64 microbench throughput)", current.derived.int64OverheadRatios));
summaryLines.push(ratioTable("Particles @:rustStruct Overhead (x vs idiomatic Rust Copy structs; report-only)", current.derived.particlesOverheadRatios));
summaryLines.push(ratioTable("Particles ordinary class vs handwritten Rc<RefCell> object model (report-only)", current.derived.particlesRcModelRatios));
summaryLines.push(ratioTable("Strings Overhead (x vs idiomatic Rust String code over ten string cases; report-only)", current.derived.stringsOverheadRatios));
summaryLines.push(ratioTable("Chat Profile Spread (x vs fastest/smallest chat profile in this run; startup-weighted)", current.derived.chatRelativeToMin));

summaryLines.push("### Process-Batch Runtime Stats (median/MAD)");
summaryLines.push(`- hot_loop_inproc portable: mean=${current.runtimeStats.hotLoopInproc.portable.meanMs.toFixed(3)}ms, median=${current.runtimeStats.hotLoopInproc.portable.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.hotLoopInproc.portable.madMs.toFixed(3)}ms, n=${current.runtimeStats.hotLoopInproc.portable.iterations}`);
summaryLines.push(`- hot_loop_inproc metal: mean=${current.runtimeStats.hotLoopInproc.metal.meanMs.toFixed(3)}ms, median=${current.runtimeStats.hotLoopInproc.metal.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.hotLoopInproc.metal.madMs.toFixed(3)}ms, n=${current.runtimeStats.hotLoopInproc.metal.iterations}`);
summaryLines.push(`- hot_loop_inproc pure: mean=${current.runtimeStats.hotLoopInproc.pure.meanMs.toFixed(3)}ms, median=${current.runtimeStats.hotLoopInproc.pure.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.hotLoopInproc.pure.madMs.toFixed(3)}ms, n=${current.runtimeStats.hotLoopInproc.pure.iterations}`);
summaryLines.push(`- hot_loop_no_hxrt metal: mean=${current.runtimeStats.hotLoopNoHxrt.metal.meanMs.toFixed(3)}ms, median=${current.runtimeStats.hotLoopNoHxrt.metal.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.hotLoopNoHxrt.metal.madMs.toFixed(3)}ms, n=${current.runtimeStats.hotLoopNoHxrt.metal.iterations}`);
summaryLines.push(`- hot_loop_no_hxrt pure: mean=${current.runtimeStats.hotLoopNoHxrt.pure.meanMs.toFixed(3)}ms, median=${current.runtimeStats.hotLoopNoHxrt.pure.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.hotLoopNoHxrt.pure.madMs.toFixed(3)}ms, n=${current.runtimeStats.hotLoopNoHxrt.pure.iterations}`);
summaryLines.push(`- bytes portable: mean=${current.runtimeStats.bytes.portable.meanMs.toFixed(3)}ms, median=${current.runtimeStats.bytes.portable.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.bytes.portable.madMs.toFixed(3)}ms, n=${current.runtimeStats.bytes.portable.iterations}`);
summaryLines.push(`- bytes metal: mean=${current.runtimeStats.bytes.metal.meanMs.toFixed(3)}ms, median=${current.runtimeStats.bytes.metal.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.bytes.metal.madMs.toFixed(3)}ms, n=${current.runtimeStats.bytes.metal.iterations}`);
summaryLines.push(`- bytes pure: mean=${current.runtimeStats.bytes.pure.meanMs.toFixed(3)}ms, median=${current.runtimeStats.bytes.pure.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.bytes.pure.madMs.toFixed(3)}ms, n=${current.runtimeStats.bytes.pure.iterations}`);
summaryLines.push(`- json portable: mean=${current.runtimeStats.json.portable.meanMs.toFixed(3)}ms, median=${current.runtimeStats.json.portable.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.json.portable.madMs.toFixed(3)}ms, n=${current.runtimeStats.json.portable.iterations}`);
summaryLines.push(`- json metal: mean=${current.runtimeStats.json.metal.meanMs.toFixed(3)}ms, median=${current.runtimeStats.json.metal.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.json.metal.madMs.toFixed(3)}ms, n=${current.runtimeStats.json.metal.iterations}`);
summaryLines.push(`- json pure: mean=${current.runtimeStats.json.pure.meanMs.toFixed(3)}ms, median=${current.runtimeStats.json.pure.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.json.pure.madMs.toFixed(3)}ms, n=${current.runtimeStats.json.pure.iterations}`);
summaryLines.push(`- json_schema_validate portable: mean=${current.runtimeStats.jsonSchemaValidate.portable.meanMs.toFixed(3)}ms, median=${current.runtimeStats.jsonSchemaValidate.portable.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.jsonSchemaValidate.portable.madMs.toFixed(3)}ms, n=${current.runtimeStats.jsonSchemaValidate.portable.iterations}`);
summaryLines.push(`- json_schema_validate metal: mean=${current.runtimeStats.jsonSchemaValidate.metal.meanMs.toFixed(3)}ms, median=${current.runtimeStats.jsonSchemaValidate.metal.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.jsonSchemaValidate.metal.madMs.toFixed(3)}ms, n=${current.runtimeStats.jsonSchemaValidate.metal.iterations}`);
summaryLines.push(`- json_schema_validate pure: mean=${current.runtimeStats.jsonSchemaValidate.pure.meanMs.toFixed(3)}ms, median=${current.runtimeStats.jsonSchemaValidate.pure.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.jsonSchemaValidate.pure.madMs.toFixed(3)}ms, n=${current.runtimeStats.jsonSchemaValidate.pure.iterations}`);
summaryLines.push(`- int64 portable: mean=${current.runtimeStats.int64.portable.meanMs.toFixed(3)}ms, median=${current.runtimeStats.int64.portable.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.int64.portable.madMs.toFixed(3)}ms, n=${current.runtimeStats.int64.portable.iterations}`);
summaryLines.push(`- int64 metal: mean=${current.runtimeStats.int64.metal.meanMs.toFixed(3)}ms, median=${current.runtimeStats.int64.metal.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.int64.metal.madMs.toFixed(3)}ms, n=${current.runtimeStats.int64.metal.iterations}`);
summaryLines.push(`- int64 pure: mean=${current.runtimeStats.int64.pure.meanMs.toFixed(3)}ms, median=${current.runtimeStats.int64.pure.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.int64.pure.madMs.toFixed(3)}ms, n=${current.runtimeStats.int64.pure.iterations}`);
summaryLines.push(`- particles portable: mean=${current.runtimeStats.particles.portable.meanMs.toFixed(3)}ms, median=${current.runtimeStats.particles.portable.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.particles.portable.madMs.toFixed(3)}ms, n=${current.runtimeStats.particles.portable.iterations}`);
summaryLines.push(`- particles metal: mean=${current.runtimeStats.particles.metal.meanMs.toFixed(3)}ms, median=${current.runtimeStats.particles.metal.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.particles.metal.madMs.toFixed(3)}ms, n=${current.runtimeStats.particles.metal.iterations}`);
summaryLines.push(`- particles pure: mean=${current.runtimeStats.particles.pure.meanMs.toFixed(3)}ms, median=${current.runtimeStats.particles.pure.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.particles.pure.madMs.toFixed(3)}ms, n=${current.runtimeStats.particles.pure.iterations}`);
summaryLines.push(`- particles class portable: mean=${current.runtimeStats.particles.classPortable.meanMs.toFixed(3)}ms, median=${current.runtimeStats.particles.classPortable.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.particles.classPortable.madMs.toFixed(3)}ms, n=${current.runtimeStats.particles.classPortable.iterations}`);
summaryLines.push(`- particles class metal: mean=${current.runtimeStats.particles.classMetal.meanMs.toFixed(3)}ms, median=${current.runtimeStats.particles.classMetal.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.particles.classMetal.madMs.toFixed(3)}ms, n=${current.runtimeStats.particles.classMetal.iterations}`);
summaryLines.push(`- particles pure Rc model: mean=${current.runtimeStats.particles.pureRc.meanMs.toFixed(3)}ms, median=${current.runtimeStats.particles.pureRc.medianMs.toFixed(3)}ms, mad=${current.runtimeStats.particles.pureRc.madMs.toFixed(3)}ms, n=${current.runtimeStats.particles.pureRc.iterations}`);
for (const lane of ["portable", "metal", "pure"]) {
  const stats = current.runtimeStats.strings[lane];
  summaryLines.push(`- strings ${lane}: mean=${stats.meanMs.toFixed(3)}ms, median=${stats.medianMs.toFixed(3)}ms, mad=${stats.madMs.toFixed(3)}ms, n=${stats.iterations}`);
}
summaryLines.push("");

summaryLines.push("### Portable vs Metal Convergence");
summaryLines.push(
  `- array runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.array.runtimeRatio)}x ` +
    `(target <= ${portableMetalArrayMax.toFixed(3)}x, ` +
    `${convergenceChecks.arrayRuntimePortableVsMetal.pass ? "target met" : "target not met"})`
);
summaryLines.push(
  `- hot_loop_inproc runtime portable/metal: ` +
    `${formatRatio(current.derived.portableVsMetalConvergence.hotLoopInproc.runtimeRatio)}x ` +
    `(target <= ${portableMetalHotLoopInprocMax.toFixed(3)}x, ` +
    `${convergenceChecks.hotLoopInprocRuntimePortableVsMetal.pass ? "target met" : "target not met"})`
);
summaryLines.push(
  `- bytes runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.bytes.runtimeRatio)}x ` +
    `(target <= ${portableMetalBytesMax.toFixed(3)}x, ` +
    `${convergenceChecks.bytesRuntimePortableVsMetal.pass ? "target met" : "target not met"})`
);
summaryLines.push(
  `- json runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.json.runtimeRatio)}x ` +
    `(target <= ${portableMetalJsonMax.toFixed(3)}x, ` +
    `${convergenceChecks.jsonRuntimePortableVsMetal.pass ? "target met" : "target not met"})`
);
summaryLines.push(
  `- json_schema_validate runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.jsonSchemaValidate.runtimeRatio)}x ` +
    `(target <= ${portableMetalJsonMax.toFixed(3)}x, ` +
    `${convergenceChecks.jsonSchemaValidateRuntimePortableVsMetal.pass ? "target met" : "target not met"})`
);
summaryLines.push(
  `- int64 runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.int64.runtimeRatio)}x ` +
    `(target <= ${portableMetalInt64Max.toFixed(3)}x, ` +
    `${convergenceChecks.int64RuntimePortableVsMetal.pass ? "target met" : "target not met"})`
);
if (activeGate != null) {
  summaryLines.push(
    `- [gate] array runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.array.runtimeRatio)}x ` +
      `(target <= ${activeGate.portableMetalArrayMax.toFixed(3)}x, ` +
      `${gateConvergenceChecks.arrayRuntimePortableVsMetal?.pass ? "target met" : "target not met"})`
  );
  summaryLines.push(
    `- [gate] hot_loop_inproc runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.hotLoopInproc.runtimeRatio)}x ` +
      `(target <= ${activeGate.portableMetalHotLoopInprocMax.toFixed(3)}x, ` +
      `${gateConvergenceChecks.hotLoopInprocRuntimePortableVsMetal?.pass ? "target met" : "target not met"})`
  );
  summaryLines.push(
    `- [warning-only] bytes runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.bytes.runtimeRatio)}x ` +
      `(target <= ${activeGate.portableMetalBytesMax.toFixed(3)}x, ` +
      `${gateConvergenceChecks.bytesRuntimePortableVsMetal?.pass ? "target met" : "target not met"})`
  );
  summaryLines.push(
    `- [gate] json runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.json.runtimeRatio)}x ` +
      `(target <= ${activeGate.portableMetalJsonMax.toFixed(3)}x, ` +
      `${gateConvergenceChecks.jsonRuntimePortableVsMetal?.pass ? "target met" : "target not met"})`
  );
  summaryLines.push(
    `- [gate] json_schema_validate runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.jsonSchemaValidate.runtimeRatio)}x ` +
      `(target <= ${activeGate.portableMetalJsonMax.toFixed(3)}x, ` +
      `${gateConvergenceChecks.jsonSchemaValidateRuntimePortableVsMetal?.pass ? "target met" : "target not met"})`
  );
  summaryLines.push(
    `- [gate] int64 runtime portable/metal: ${formatRatio(current.derived.portableVsMetalConvergence.int64.runtimeRatio)}x ` +
      `(target <= ${activeGate.portableMetalInt64Max.toFixed(3)}x, ` +
      `${gateConvergenceChecks.int64RuntimePortableVsMetal?.pass ? "target met" : "target not met"})`
  );
}
summaryLines.push("");

const metalHotLoopTarget = 1.05;
const metalHotLoopRatio = Number(current.derived.hotLoopInprocOverheadRatios.metal.runtimeRatio);
const metalNoHxrtHotLoopRatio = Number(current.derived.hotLoopNoHxrtOverheadRatios.metal.runtimeRatio);
summaryLines.push("### Target Tracking");
summaryLines.push(`- metal hot-loop process-batch runtime target: <= ${metalHotLoopTarget.toFixed(3)}x pure Rust`);
summaryLines.push(
  `- metal hot-loop process-batch runtime current: ${metalHotLoopRatio.toFixed(3)}x ` +
    `(${metalHotLoopRatio <= metalHotLoopTarget ? "target met" : "target not met"})`
);
summaryLines.push(`- metal no-hxrt hot-loop process-batch runtime current: ${metalNoHxrtHotLoopRatio.toFixed(3)}x pure Rust`);
summaryLines.push("");

if (warnings.length > 0) {
  summaryLines.push("### Soft Budget Warnings");
  for (const warning of warnings) {
    summaryLines.push(`- ${warning}`);
  }
} else {
  summaryLines.push("### Soft Budget Warnings");
  summaryLines.push("- none");
}
summaryLines.push("");

if (hardFailures.length > 0) {
  summaryLines.push("### Hard Gate Failures");
  for (const failure of hardFailures) {
    summaryLines.push(`- ${failure}`);
  }
} else {
  summaryLines.push("### Hard Gate Failures");
  summaryLines.push("- none");
}
summaryLines.push("");

fs.writeFileSync(summaryPath, `${summaryLines.join("\n")}\n`);

console.log(`[hxrt-perf] mode=${comparison.mode} gate=${gateMode} warnings=${warnings.length} failures=${hardFailures.length}`);
NODE

warning_count=0
if [[ -s "$warnings_txt" ]]; then
  while IFS= read -r warning; do
    [[ -n "$warning" ]] || continue
    warning_count=$((warning_count + 1))
    echo "::warning::[hxrt-perf] $warning"
  done < "$warnings_txt"
fi

failure_count=0
if [[ -s "$failures_txt" ]]; then
  while IFS= read -r failure; do
    [[ -n "$failure" ]] || continue
    failure_count=$((failure_count + 1))
    echo "::error::[hxrt-perf] $failure"
  done < "$failures_txt"
fi

if [[ -n "${GITHUB_STEP_SUMMARY:-}" && -f "$summary_md" ]]; then
  {
    echo ""
    cat "$summary_md"
    echo ""
  } >> "$GITHUB_STEP_SUMMARY"
fi

if [[ -f "$baseline_file" ]]; then
  cp "$baseline_file" "$results_dir/baseline_used.json"
fi

log "done (warnings=$warning_count)"
log "metrics: $(display_path "$current_json")"
log "comparison: $(display_path "$comparison_json")"
log "summary: $(display_path "$summary_md")"

if [[ "$failure_count" -gt 0 ]]; then
  fail "hard performance gate failed (${failure_count} violation(s)); see $(display_path "$comparison_json")"
fi
