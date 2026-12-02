#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SNAP_DIR="$ROOT_DIR/test/snapshot"
source "$ROOT_DIR/scripts/ci/timed-command.sh"

HAXE_BIN="${HAXE_BIN:-}"
if [[ -z "$HAXE_BIN" ]]; then
  if [[ -x "$ROOT_DIR/node_modules/.bin/haxe" ]]; then
    HAXE_BIN="$ROOT_DIR/node_modules/.bin/haxe"
  else
    HAXE_BIN="haxe"
  fi
fi

usage() {
  cat <<'EOUSAGE'
Usage: test/run-snapshots.sh [--case NAME] [--update] [--clippy] [--no-diff]

Runs snapshot tests:
  - regenerates each test's out*/ via `haxe compile*.hxml`
  - optionally updates intended*/ (golden) outputs with --update
  - diffs intended*/ vs out*/
  - runs `cargo fmt` and `cargo build` for each generated crate (quiet by default; set `SNAP_CARGO_QUIET=0` for verbose logs)
  - optionally runs `cargo clippy` correctness/suspicious lints for a small curated subset of cases

Options:
  --case NAME   Run a single snapshot case directory (by folder name); fail if none is runnable.
  --update      Replace intended*/ with the newly generated out*/ (excluding Cargo.lock/target/_GeneratedFiles.json).
  --clippy      After `cargo build`, also run a curated `cargo clippy` check for selected cases.
               This intentionally does NOT enforce full clippy style cleanliness for generated code.
               Selection:
                 - If `--case` is set: runs for that case.
                 - Else if `SNAP_CLIPPY_CASES` is set: comma/space-separated list (e.g. "v1_smoke,portable_profile_smoke").
                 - Else: default curated list (see script).
  --no-diff     Skip intended*/ diffs and stdout snapshot checks.
               Useful for host smoke runs where we only care about compile/build health.

Snapshot variants:
  A case may include multiple compile files:
    - compile.hxml              (default variant) -> out/ and intended/
    - compile.<variant>.hxml    (extra variants)  -> out_<variant>/ and intended_<variant>/

  The runner always overrides `-D rust_output=...` so each compile file can stay minimal.
EOUSAGE
}

only_case=""
update_intended=0
run_clippy=0
no_diff=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --case)
      if [[ -z "${2:-}" || "${2:-}" == -* ]]; then
        echo "error: --case requires a snapshot folder name" >&2
        exit 2
      fi
      only_case="$2"
      shift 2
      ;;
    --update)
      update_intended=1
      shift
      ;;
    --clippy)
      run_clippy=1
      shift
      ;;
    --no-diff)
      no_diff=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "error: unknown arg: $1" >&2
      usage >&2
      exit 2
      ;;
  esac
done

if [[ "$HAXE_BIN" == */* ]]; then
  if [[ ! -x "$HAXE_BIN" ]]; then
    echo "error: haxe not found or not executable: $HAXE_BIN" >&2
    exit 2
  fi
else
  if ! command -v "$HAXE_BIN" >/dev/null 2>&1; then
    echo "error: haxe not found in PATH (HAXE_BIN=$HAXE_BIN)" >&2
    exit 2
  fi
fi

if ! command -v cargo >/dev/null 2>&1; then
  echo "error: cargo not found in PATH" >&2
  exit 2
fi

# Snapshot harness performance + disk hygiene:
# Use a shared *base* cache directory, but isolate Cargo target dirs per case/variant.
# This avoids binary collisions because snapshot crates commonly share the same crate name.
#
# Override with:
# - `SNAP_CARGO_TARGET_DIR=/path/to/base`
# - or pre-set `CARGO_TARGET_DIR=/path/to/base`
if [[ -n "${SNAP_CARGO_TARGET_DIR:-}" ]]; then
  SNAP_CARGO_TARGET_BASE="$SNAP_CARGO_TARGET_DIR"
elif [[ -n "${CARGO_TARGET_DIR:-}" ]]; then
  SNAP_CARGO_TARGET_BASE="$CARGO_TARGET_DIR"
else
  SNAP_CARGO_TARGET_BASE="$ROOT_DIR/.cache/snapshots-target"
fi

fail=0
selected_cases=0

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

SNAP_CARGO_QUIET="${SNAP_CARGO_QUIET:-1}"

run_timed_step() {
  local label="$1"
  shift
  ci_run_timed_command "$label" "  start: " "  done:  " 2 "$@"
}

should_run_clippy_for_case() {
  local case_name="$1"

  [[ "$run_clippy" == "1" ]] || return 1

  if [[ -n "$only_case" ]]; then
    [[ "$case_name" == "$only_case" ]]
    return
  fi

  local configured="${SNAP_CLIPPY_CASES:-}"
  if [[ -n "$configured" ]]; then
    # Normalize: commas -> spaces, then match whole words.
    configured="${configured//,/ }"
    [[ " $configured " == *" $case_name "* ]]
    return
  fi

  # Default curated list: keep this short so CI stays fast.
  [[ "$case_name" == "v1_smoke" || "$case_name" == "portable_profile_smoke" || "$case_name" == "metal_v1_smoke" ]]
}

for case_dir in "$SNAP_DIR"/*; do
  [[ -d "$case_dir" ]] || continue
  # At least one compile file must exist for this snapshot case.
  has_compile=0
  if [[ -f "$case_dir/compile.hxml" ]]; then
    has_compile=1
  else
    for _ in "$case_dir"/compile.*.hxml; do
      if [[ -f "$_" ]]; then
        has_compile=1
        break
      fi
    done
  fi
  [[ "$has_compile" == "1" ]] || continue

  case_name="$(basename "$case_dir")"
  if [[ -n "$only_case" && "$case_name" != "$only_case" ]]; then
    continue
  fi

  selected_cases=$((selected_cases + 1))
  echo "[snap] $case_name"

  compile_files=()
  if [[ -f "$case_dir/compile.hxml" ]]; then
    compile_files+=("compile.hxml")
  fi
  for f in "$case_dir"/compile.*.hxml; do
    [[ -f "$f" ]] || continue
    compile_files+=("$(basename "$f")")
  done

  for compile_file in "${compile_files[@]}"; do
    variant=""
    if [[ "$compile_file" != "compile.hxml" ]]; then
      variant="${compile_file#compile.}"
      variant="${variant%.hxml}"
      variant="${variant//./_}"
    fi

    out_base="out"
    intended_base="intended"
    if [[ -n "$variant" ]]; then
      out_base="out_${variant}"
      intended_base="intended_${variant}"
    fi

    out_dir="$case_dir/$out_base"
    intended_dir="$case_dir/$intended_base"
    case_target_dir="$SNAP_CARGO_TARGET_BASE/$case_name/$out_base"

    expects_stdout=0
    if [[ "$no_diff" != "1" && -f "$intended_dir/stdout.txt" ]]; then
      expects_stdout=1
    fi

    if ! grep -qE '^-main[[:space:]]+' "$case_dir/$compile_file"; then
      echo "  error: $compile_file must include '-main <Class>' (required for reliable main detection)" >&2
      fail=1
      continue
    fi

    rm -rf "$out_dir"
    # Snapshots do their own cargo build step below; keep codegen-only during compilation.
    if ! run_timed_step "compile: $case_name/$compile_file -> $out_base" \
      bash -c 'cd "$1" && "$2" "$3" -D rust_output="$4" -D rust_no_build' _ "$case_dir" "$HAXE_BIN" "$compile_file" "$out_base"; then
      echo "  compile failed: $case_name/$compile_file" >&2
      fail=1
      continue
    fi

    # Cargo ignores undeclared `.rs` files, so check that emitted module files and `mod` items agree.
    if [[ -f "$out_dir/Cargo.toml" && -d "$out_dir/src" ]] && ! node "$ROOT_DIR/scripts/ci/check-declared-rust-modules.js" "$out_dir"; then
      echo "  undeclared or missing Rust module files: $out_dir" >&2
      fail=1
    fi

    if [[ -f "$out_dir/Cargo.toml" ]]; then
      if ! run_timed_step "cargo fmt: $case_name/$out_base" \
        bash -c 'cd "$1" && CARGO_TARGET_DIR="$2" cargo fmt >/dev/null' _ "$out_dir" "$case_target_dir"; then
        echo "  cargo fmt failed: $out_dir" >&2
        fail=1
      fi

      if ! run_timed_step "cargo build: $case_name/$out_base" \
        bash -c '
          cd "$1"
          case "$3" in
            1|true|TRUE|yes|YES|on|ON)
              CARGO_TARGET_DIR="$2" cargo build -q
              ;;
            *)
              CARGO_TARGET_DIR="$2" cargo build
              ;;
          esac
        ' _ "$out_dir" "$case_target_dir" "$SNAP_CARGO_QUIET"; then
        echo "  cargo build failed: $out_dir" >&2
        fail=1
      fi

      if should_run_clippy_for_case "$case_name"; then
        if ! run_timed_step "cargo clippy: $case_name/$out_base" \
          bash -c 'cd "$1" && CARGO_TARGET_DIR="$2" cargo clippy -q -- -A clippy::all -D clippy::correctness -D clippy::suspicious' _ "$out_dir" "$case_target_dir"; then
          echo "  cargo clippy failed: $out_dir" >&2
          fail=1
        fi
      fi
    fi

    if [[ "$update_intended" == "1" ]]; then
      # Let rsync delete obsolete generated files while protecting excluded
      # stdout expectations until a successful runtime update replaces them.
      mkdir -p "$intended_dir"
      # Source-map bytes and lookup semantics have their own repeatability/adversarial contract.
      # Keeping that generated diagnostic artifact out of 138 Rust golden trees avoids duplicating
      # the same schema evidence while ordinary snapshots continue to own printable Rust bytes.
      rsync -a --delete \
        --exclude "_GeneratedFiles.json" \
        --exclude "rust-source-map.json" \
        --exclude "Cargo.lock" \
        --exclude "stdout.txt" \
        --exclude "target" \
        "$out_dir/" "$intended_dir/"
    fi

    if [[ "$no_diff" != "1" ]]; then
      if [[ ! -d "$intended_dir" ]]; then
        echo "  error: missing $intended_base/ directory: $intended_dir" >&2
        echo "  hint: run: test/run-snapshots.sh --case $case_name --update" >&2
        fail=1
        continue
      fi
    else
      echo "  skip intended/stdout diff checks (--no-diff)"
    fi

    if [[ "$no_diff" != "1" && -f "$out_dir/Cargo.toml" ]]; then
      # Optional: runtime stdout snapshot (deterministic cases only).
      # If intended*/stdout.txt exists (or existed before --update), run the compiled binary and compare stdout.
      if [[ "$expects_stdout" == "1" ]]; then
        actual_stdout="$case_dir/.stdout.actual"
        if ! run_timed_step "cargo run stdout: $case_name/$out_base" \
          bash -c 'cd "$1" && CARGO_TARGET_DIR="$2" cargo run -q > "$3"' _ "$out_dir" "$case_target_dir" "$actual_stdout"; then
          echo "  cargo run failed: $out_dir" >&2
          fail=1
        else
          if [[ "$update_intended" == "1" ]]; then
            cp "$actual_stdout" "$intended_dir/stdout.txt"
          fi
          if ! diff -u "$intended_dir/stdout.txt" "$actual_stdout"; then
            fail=1
          fi
        fi
        rm -f "$actual_stdout"
      fi
    fi

    if [[ "$no_diff" != "1" ]]; then
      if ! run_timed_step "diff: $case_name/$out_base" \
        diff -ru \
          -x "_GeneratedFiles.json" \
          -x "rust-source-map.json" \
          -x "Cargo.lock" \
          -x "stdout.txt" \
          -x "target" \
          "$intended_dir" "$out_dir"; then
        fail=1
      fi
    fi
  done
done

# An empty selection is a usage/configuration error, never passing evidence.
if [[ "$selected_cases" == "0" ]]; then
  if [[ -n "$only_case" ]]; then
    echo "error: no runnable snapshot case: $only_case" >&2
  else
    echo "error: no runnable snapshot cases found" >&2
  fi
  exit 2
fi

exit "$fail"
