#!/usr/bin/env bash
set -euo pipefail

root_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
policy_script="$root_dir/scripts/ci/rust-toolchain-policy.js"
tmp_root="$(mktemp -d "${TMPDIR:-/tmp}/reflaxe-rust-toolchain-floor.XXXXXX")"

cleanup() {
  rm -rf "$tmp_root"
}
trap cleanup EXIT

minimum="$(node "$policy_script" --print minimum)"
resolver="$(node "$policy_script" --print resolver)"
actual="$(rustc --version | sed -n 's/^rustc \([^ ]*\).*/\1/p')"

if ! node "$policy_script" --assert-supported "$actual"; then
  exit 1
fi

if [[ "${RUST_TOOLCHAIN_EXPECT_MINIMUM:-0}" == "1" && "$actual" != "$minimum" ]]; then
  echo "[rust-toolchain-floor] ERROR: minimum-lane CI resolved rustc $actual; expected exact baseline $minimum." >&2
  exit 1
fi

haxe_bin="${HAXE_BIN:-}"
if [[ -z "$haxe_bin" ]]; then
  if [[ -x "$root_dir/node_modules/.bin/haxe" ]]; then
    haxe_bin="$root_dir/node_modules/.bin/haxe"
  else
    haxe_bin="haxe"
  fi
fi

out_dir="$tmp_root/generated"
(cd "$root_dir/test/snapshot/v1_smoke" && "$haxe_bin" compile.hxml -D rust_no_build -D "rust_output=$out_dir")

for manifest in "$out_dir/Cargo.toml" "$out_dir/hxrt/Cargo.toml"; do
  if ! grep -Fxq "rust-version = \"$minimum\"" "$manifest"; then
    echo "[rust-toolchain-floor] ERROR: generated manifest does not declare rust-version $minimum: $manifest" >&2
    exit 1
  fi
  if ! grep -Fxq "resolver = \"$resolver\"" "$manifest"; then
    echo "[rust-toolchain-floor] ERROR: generated manifest does not declare Cargo resolver $resolver: $manifest" >&2
    exit 1
  fi
done

# Haxe Int arithmetic wraps on overflow (haxe_rust-s4z6). The generated manifest turns off debug-build
# overflow checks, and a generated program prints the interpreter's answers in debug and release builds.
if ! grep -Fxq "[profile.dev]" "$out_dir/Cargo.toml" || ! grep -Fxq "overflow-checks = false" "$out_dir/Cargo.toml"; then
  echo "[rust-toolchain-floor] ERROR: generated manifest does not disable debug overflow checks (Haxe Int wraps): $out_dir/Cargo.toml" >&2
  exit 1
fi
overflow_fixture="$root_dir/test/semantic_diff/int_overflow_wrapping"
overflow_expected="$(cd "$overflow_fixture" && "$haxe_bin" -cp . -main Main --interp)"
for overflow_profile in portable metal; do
  overflow_out="$tmp_root/int-overflow-$overflow_profile"
  (cd "$overflow_fixture" && "$haxe_bin" -cp . -lib reflaxe.rust -D "reflaxe_rust_profile=$overflow_profile" -D rust_no_build \
    -D "rust_output=$overflow_out" -main Main)
  for overflow_mode in debug release; do
    overflow_args=(run -q)
    if [[ "$overflow_mode" == "release" ]]; then
      overflow_args+=(--release)
    fi
    # Capture the status explicitly: a Rust overflow panic must report the comparison failure, not end the
    # script through `set -e` without a message.
    overflow_status=0
    overflow_actual="$(cd "$overflow_out" && CARGO_TARGET_DIR="$tmp_root/int-overflow-target-$overflow_profile" cargo "${overflow_args[@]}" 2>&1)" || overflow_status=$?
    if [[ "$overflow_status" -ne 0 || "$overflow_actual" != "$overflow_expected" ]]; then
      echo "[rust-toolchain-floor] ERROR: Int overflow output differs from haxe --interp in a $overflow_profile $overflow_mode build (exit $overflow_status)." >&2
      diff <(printf '%s\n' "$overflow_expected") <(printf '%s\n' "$overflow_actual") >&2 || true
      exit 1
    fi
  done
done

# A generated application owns its Cargo.lock. Recompilation may replace compiler-owned source and
# manifests, but it must not silently rewrite or delete the reviewed dependency selection.
printf '# application-owned lock sentinel\n' > "$out_dir/Cargo.lock"
cp "$out_dir/Cargo.lock" "$tmp_root/expected-Cargo.lock"
(cd "$root_dir/test/snapshot/v1_smoke" && "$haxe_bin" compile.hxml -D rust_no_build -D "rust_output=$out_dir")
if ! cmp -s "$tmp_root/expected-Cargo.lock" "$out_dir/Cargo.lock"; then
  echo "[rust-toolchain-floor] ERROR: generated crate regeneration did not preserve application Cargo.lock bytes." >&2
  exit 1
fi

if [[ "$actual" == "$minimum" ]]; then
  unsupported="$(node -e 'const m=/^([0-9]+)\.([0-9]+)\.([0-9]+)$/.exec(process.argv[1]); console.log(`${m[1]}.${BigInt(m[2]) + 1n}.0`)' "$minimum")"
  probe="$tmp_root/unsupported-probe"
  mkdir -p "$probe/src"
  printf 'fn main() {}\n' > "$probe/src/main.rs"
  printf '[package]\nname = "unsupported_floor_probe"\nversion = "0.1.0"\nedition = "2021"\nrust-version = "%s"\n' "$unsupported" > "$probe/Cargo.toml"

  set +e
  cargo check --manifest-path "$probe/Cargo.toml" > "$probe/cargo.log" 2>&1
  cargo_status=$?
  set -e
  if [[ "$cargo_status" -eq 0 ]]; then
    echo "[rust-toolchain-floor] ERROR: Cargo accepted a manifest requiring unsupported rustc $unsupported on rustc $actual." >&2
    exit 1
  fi
  if ! grep -Fq "requires rustc $unsupported" "$probe/cargo.log"; then
    echo "[rust-toolchain-floor] ERROR: Cargo rejection did not provide the expected required-version guidance." >&2
    sed -n '1,120p' "$probe/cargo.log" >&2
    exit 1
  fi
fi

echo "[rust-toolchain-floor] OK (minimum=$minimum actual=$actual resolver=$resolver generated Cargo metadata and application lock preservation enforced)"
