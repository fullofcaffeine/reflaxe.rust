# HXRT Overhead Benchmarks

This benchmark tracks the overhead added by the Haxe runtime layer (`hxrt`) in generated Rust crates.

## Current evidence limit

The historical `hot_loop_inproc` and `hot_loop_no_hxrt` ratios do not prove arithmetic performance.
An optimized build of the handwritten baseline removed its complete arithmetic workload.
The runtime-free Haxe fixture also had no observable result. Increasing the sample count cannot repair this defect.

The repaired hot-loop fixtures use opaque inputs and emit a checked four-byte checksum.
All three Haxe lanes use the same source. Each measured hot-loop process must emit `c1 0a 37 00`.
The optimization barrier and checksum writer use typed Rust-native APIs in every lane.
The `portable` lane therefore measures that compiler profile with native instrumentation;
it does not prove that this benchmark source is portable to other Haxe targets.
Its native-import warning is expected and must not be presented as warning-clean output.
The independent checksum regression and the timing-output regression run through `npm run test:perf:contract`.
Optimized-code inspection remains necessary: a correct checksum alone does not prove that the loop survived optimization.

The committed baseline was regenerated with the repaired workload on 2026-11-30 (commit `b4ec4d04`;
task `haxe_rust-h2ym`, closed). Its hot-loop ratios are about 1.0 in both profiles, measured as
whole-process time on one host. That is evidence for this small arithmetic loop only. It does not
establish performance for larger systems workloads. Ratios recorded before that date are not valid.

Reports identify the repaired workload as `opaque-input-checksum-v1` in `protocol.hotLoopWorkload`.
Reports also identify the timing boundary in `protocol.inprocTimingScope` as
`whole_process_including_startup_and_output`. Baseline generation copies both fields
from the current report. PR and nightly gates reject either field when missing or different.
Soft mode reports the mismatch as a warning. Incompatible hot-loop baseline comparisons are skipped; other families retain their existing checks.
Current-run portable/metal convergence checks still apply. The committed baseline carries both protocol fields.

It is intentionally lightweight and CI-friendly:

- It supports gate modes: `soft`, `pr`, `nightly`.
- `soft` emits warnings only.
- `pr` enforces coarse hard-fail thresholds for major regressions.
- `nightly` enforces tighter hard-fail thresholds.
- It always publishes machine-readable artifacts.

## Why this exists

`hxrt` preserves Haxe semantics (dynamic values, exceptions, arrays, threading/runtime glue) while targeting Rust.
That semantic compatibility has a measurable footprint cost compared to pure hand-written Rust.

This benchmark keeps that cost visible over time so regressions are noticed early.

## Cases and measurements

The script benchmarks eleven cases:

1. `hello`:
   - `examples/hello` across `portable`, `metal`
   - hand-written pure Rust `println!` baseline
2. `array`:
   - `test/snapshot/for_array` across `portable`, `metal`
   - hand-written pure Rust array-loop baseline
3. `hot_loop`:
   - `test/perf/hot_loop` across `portable`, `metal`
   - hand-written pure Rust hot-loop baseline
   - startup-weighted runtime signal for a heavy workload
4. `hot_loop_inproc`:
   - `test/perf/hot_loop_inproc` across `portable`, `metal`
   - hand-written pure Rust arithmetic-batch baseline
   - intended arithmetic performance signal; fresh evidence is required after the observability repair
5. `hot_loop_no_hxrt`:
   - the same `test/perf/hot_loop_inproc` source in `metal` with `-D rust_no_hxrt`
   - hand-written pure Rust arithmetic-batch baseline
   - compares the no-runtime metal path with pure Rust; renewed parity claims require fresh measurements
6. `bytes`:
   - `test/perf/bytes` across `portable`, `metal`
   - hand-written pure Rust bytes microbench baseline
   - used to track `haxe.io.Bytes` mutation/access hot paths
7. `json`:
   - `test/perf/json` across `portable`, `metal`
   - hand-written pure Rust `serde_json` parse/stringify baseline
   - used to track `haxe.Json` dynamic boundary overhead
8. `json_schema_validate`:
   - `test/perf/json_schema_validate` across `portable`, `metal`
   - hand-written pure Rust `serde_json::Value` parse plus typed schema-validation baseline
   - used to track `haxe.Json.parseValue` and typed validation boundary overhead
9. `int64`:
   - `test/perf/int64` across `portable`, `metal`
   - hand-written pure Rust `i64` arithmetic/bitops baseline
   - since haxe_rust-88cu `haxe.Int64` is a native `i64`, so this lane compares native code with
     handwritten `i64`; the fixture still needs opaque inputs and an observable result (haxe_rust-ttld)
10. `particles`:
   - `test/perf/particles` across `portable`, `metal`: 10,000 particles advance 1,000 steps with an
     immutable 2D vector (`pos = pos.add(vel.scale(dt))`), then write the truncated coordinate sum as
     four bytes
   - two Haxe lanes per profile: the vector as a `@:rustStruct` value struct (`particles_haxe_*`), and
     the same program as an ordinary class with reference semantics (`particles_class_haxe_*`, built
     with `-D particles_reference_class -D rust_no_inferred_value_structs`; without the second define
     the compiler would infer the immutable vector as a value struct)
   - two hand-written Rust references: idiomatic Rust (a `Copy` struct in a `Vec`, the fastest version
     we could write by hand), compared with the value-struct lane; and a fair object model (every
     vector a separate `Rc<RefCell<..>>` allocation, reference semantics written by hand), compared
     with the ordinary-class lane
   - timing covers the whole process, so process startup is a visible share of the idiomatic lane
     (a few milliseconds of about seven); its ratio understates the kernel-only gap
   - every lane must print the checksum an analytic oracle predicts
     (`test/scripts/perf-particles-observability.test.js`)
   - report-only (`particles_overhead`, `particlesRcModelRatios`); it never fails a gate, and
     `--update-baseline` only records a baseline for its warnings
   - latest results (2026-11-30, one Apple Silicon machine, after local arrays became a plain `Vec`):
     the `@:rustStruct` lane is about 1.0 to 1.6 times idiomatic Rust across runs (perf-script
     medians 12.9 ms portable and 12.6 ms metal against 7.9 ms; direct reruns of the same binaries
     measured between 0.9 and 1.2 times). Runs this short are dominated by startup and noise. Before
     the `Vec` change the lane took 175 ms (24 times). The ordinary-class lane is 2.2 to 2.5 times the
     handwritten `Rc<RefCell<..>>` model (937 to 1,079 ms against 428 ms).
   - 2026-12-03 (haxe_rust-epo4, same machine, heavily loaded): methods that never let `this` escape
     stopped creating an owned `HxRef` for it. The portable ordinary-class lane then retired 9% fewer
     instructions (10.28 to 9.36 billion, from `/usr/bin/time -l`) and its median time fell by about
     18%. Wall times on that loaded machine are not comparable with the earlier results above.
11. `strings`:
   - `test/perf/strings` across `portable`, `metal`: ten cases over 2,000 generated words and
     two-field records: `dto_copy` (copy each record of a shared array), `dto_read` (index a shared
     array and copy both fields into locals), `copies` (local and argument copies), `map`
     (`Map<String, Int>` get and set), `concat` (`a + b`), `interp` (string interpolation), `append`
     (`+=` loop), `buf` (`StringBuf` loop), `split_join`, and `threads` (four `sys.thread` readers of
     one shared array)
   - hand-written reference: idiomatic Rust (`String` fields cloned when a record is copied, `&str`
     borrows for reads and split fields, `push_str` accumulators, an `Arc<Vec<String>>` for the
     readers)
   - the harness times the whole workload; a binary given one case name runs only that case, for
     per-case timing (`hx_app dto_read`, `pure_strings dto_read`)
   - every lane must print the checksum an independent JavaScript replay predicts, for the whole
     workload and for each case (`test/scripts/perf-strings-observability.test.js`)
   - report-only (`strings_overhead`); it never fails a gate
   - 2026-12-03 (haxe_rust-j7q4, one Apple Silicon machine, heavily loaded): portable `String`
     became shared text (`HxString` holds an `Arc<str>`; a copy is a reference-count increment, and
     `Display` no longer copies the text). Median of three interleaved runs (15 to 21 samples each),
     whole process, before → after: whole workload 551 → 327 ms (handwritten Rust 115 ms, metal
     473 ms); `copies` 76 → 22 ms; `dto_read` 62 → 31; `dto_copy` 35 → 25; `map` 47 → 28; `concat`
     70 → 45; `interp` 77 → 53; `append` 35 → 30; `buf` 85 → 70; `split_join` 16 → 10; `threads`
     97 → 73. Startup alone takes about 6 ms in every lane. Retired instructions (`/usr/bin/time -l`)
     fell from 4.64 to 2.17 billion for the whole workload; without the 25 million of startup and
     setup, `copies` needs 7.4 times fewer, `dto_read` 3.8 times, `dto_copy` and `map` 2.3 to 2.4
     times. The records themselves (one shared, locked allocation each) are what remains in the two
     record cases. `threads` retires 3 times fewer instructions, but its time varies widely (one run
     showed no gain): the four readers now update the same reference counts.
   - 2026-12-03 (haxe_rust-ynlj, same machine, heavily loaded): a local String grown with `+=` and a
     local `StringBuf` that nothing reads while they grow became one Rust `String` grown with
     `push_str` and converted once (portable); metal's Rust `String` locals append in place. Before,
     each append copied the whole text. Retired instructions (`/usr/bin/time -l`, best of three,
     including about 25 million for startup and setup), before → after: `append` 239 → 37 million
     (portable) and 203 → 55 (metal); `buf` 549 → 39 (portable) and 568 → 57 (metal); whole workload
     2,176 → 1,486 (portable) and 3,831 → 3,184 (metal). Medians of 15 interleaved runs: `append`
     40 → 16 ms (portable) and 40 → 19 ms (metal); `buf` 92 → 12 ms and 91 → 16 ms. The other
     eight cases generate the same code and did not change. Metal `append` stays above portable
     because reading an element of a metal `Array<String>` copies the word.
12. `chat`:
   - `examples/chat_loopback` via `compile.<profile>.ci.hxml` (headless deterministic mode)
   - cross-profile spread only (no pure Rust chat baseline)

For each binary:

- release binary size (`bytes`)
- stripped size (`bytes`)
- runtime metric (`ms`) by mode:
  - `startup`: arithmetic mean over repeated process launches
  - `inproc` (legacy key): median over complete process samples, plus dispersion via MAD (median absolute deviation)

## Consumer-runtime corpus

Runtime/tool-shaped performance requests should first be mapped to the
[Consumer runtime benchmark corpus](consumer-runtime-benchmark-corpus.md).

That corpus lists product-neutral candidates for DTO/codecs, JSON/schema validation, process/tool
boundary shims, state transitions, async/runtime surfaces, and no-runtime lower-bound signals. It
does not replace this benchmark policy. Instead, candidates reuse the threshold families below unless
a new `HXRT_PERF_*` override and documented rationale are added in the same change.

For JSON specifically, the current follow-up plan is captured in
[JSON Boundary Next Slice Audit](json-boundary-next-slice-audit.md). The next benchmark expansion
should cover typed `parseValue` / schema-validation work separately from the existing dynamic
parse/stringify round trip, so runtime and generated-output improvements can be attributed without
weakening JSON semantics.

The practical rule is:

- generic pressure becomes a generic fixture,
- source contract is stated as `portable-first`, `metal-first`, or `no-runtime lower-bound`,
- and timing claims keep using the same artifact flow: `current.json`, `comparison.json`,
  `summary.md`, repeatable sample counts, and explicit gate modes.

## Benchmark protocol

Runtime measurement protocol is fixed so pass/fail decisions are explainable and repeatable:

- `startup` mode (`hello`, `array`, `hot_loop`, `chat`)
  - process is launched repeatedly with `/usr/bin/time`
  - reported runtime metric is `mean_ms`
- `inproc` mode (`hot_loop_inproc`, `hot_loop_no_hxrt`, `bytes`, `json`,
  `json_schema_validate`, `int64`)
  - each complete process is timed independently around `spawnSync`
  - timing includes process startup, the workload, output transfer, and process termination
  - this is a process-batch measurement, not a timer around only the arithmetic kernel
  - each hot-loop sample must pass its exact checksum check before its timing is accepted
  - Haxe emits a vector for the checksum and uses the native process facade to validate bytes, write, and flush; the Rust reference writes a four-byte array directly
  - the whole-process ratio includes those instrumentation differences; it is not an isolated comparison of arithmetic instructions
  - reported runtime metric is `median_ms`
  - dispersion is reported as `mad_ms`
- run counts are explicit and configurable:
  - `HXRT_PERF_HELLO_ITERS`
  - `HXRT_PERF_ARRAY_ITERS`
  - `HXRT_PERF_HOT_LOOP_ITERS`
  - `HXRT_PERF_HOT_LOOP_INPROC_RUNS`
  - `HXRT_PERF_HOT_LOOP_NO_HXRT_INPROC_RUNS`
  - `HXRT_PERF_BYTES_INPROC_RUNS`
  - `HXRT_PERF_JSON_INPROC_RUNS` (used by both `json` and `json_schema_validate`)
  - `HXRT_PERF_INT64_INPROC_RUNS`
  - `HXRT_PERF_PARTICLES_INPROC_RUNS`
  - `HXRT_PERF_CHAT_ITERS`

Default process-batch sample counts are intentionally uneven:

- `hot_loop_inproc` retains `80` samples. This historical choice does not prove near-native performance;
  the repaired workload needs fresh measurements and a noise review.
- `bytes`, `json`, and `json_schema_validate` default to `60` samples because their per-run medians
  are short enough that `20` samples produced noisy portable/metal conclusions.
- `int64` stays at `20` samples because each run is already long enough to be stable, and raising
  the sample count mostly burns CI time without improving decision quality.
- `particles` uses `15` samples for every lane. The ordinary-class lane takes about one second per run,
  so more samples would add minutes to the PR job.
- `strings` uses `15` samples for every lane (`HXRT_PERF_STRINGS_INPROC_RUNS`); the portable lane
  takes about a third of a second per run on a loaded machine.

Artifacts include protocol + runtime stats used in decisions:

- `current.json` includes `protocol` and `runtimeStats`
- `summary.md` includes process-batch runtime statistics (mean/median/MAD + sample count)
- `comparison.json` includes warning/hard-gate decisions

## Gate modes and hard thresholds

Use explicit gate mode:

```bash
bash scripts/ci/perf-hxrt-overhead.sh --gate-mode <soft|pr|nightly>
```

Modes:

- `soft` (default): warnings only.
- `pr`: coarse hard-fail thresholds (noise-tolerant major-regression guard).
- `nightly`: tighter hard-fail thresholds.

Default hard-fail thresholds:

- `pr`
  - size regression vs baseline: `+20%`
  - runtime regression vs baseline: `+25%`
  - portable/metal convergence caps:
    - `array` runtime `<= 1.20x`
    - `hot_loop_inproc` runtime `<= 1.10x`
    - `bytes` runtime warning target `<= 1.20x`
    - `json` and `json_schema_validate` runtime `<= 1.25x`
    - `int64` runtime `<= 1.20x`
- `nightly`
  - size regression vs baseline: `+8%`
  - runtime regression vs baseline: `+15%`
  - portable/metal convergence caps:
    - `array` runtime `<= 1.08x`
    - `hot_loop_inproc` runtime `<= 1.08x`
    - `bytes` runtime warning target `<= 1.08x`
    - `json` and `json_schema_validate` runtime `<= 1.12x`
    - `int64` runtime `<= 1.08x`

The runtime regression budget applies only to runtime metrics that are release-blocking signals.
`bytes` runtime ratios, including metal-vs-pure and portable-vs-metal convergence, remain
warning/artifact signals because this microbench is sensitive to scheduler/cache noise on shared
runners. Bytes size regressions are still hard-gated.

Environment overrides:

- `HXRT_PERF_GATE_MODE`
- `HXRT_PERF_PR_SIZE_FAIL_PCT`
- `HXRT_PERF_PR_RUNTIME_FAIL_PCT`
- `HXRT_PERF_PR_PORTABLE_METAL_ARRAY_MAX`
- `HXRT_PERF_PR_PORTABLE_METAL_HOT_LOOP_INPROC_MAX`
- `HXRT_PERF_PR_PORTABLE_METAL_BYTES_MAX`
- `HXRT_PERF_PR_PORTABLE_METAL_JSON_MAX`
- `HXRT_PERF_PR_PORTABLE_METAL_INT64_MAX`
- `HXRT_PERF_NIGHTLY_SIZE_FAIL_PCT`
- `HXRT_PERF_NIGHTLY_RUNTIME_FAIL_PCT`
- `HXRT_PERF_NIGHTLY_PORTABLE_METAL_ARRAY_MAX`
- `HXRT_PERF_NIGHTLY_PORTABLE_METAL_HOT_LOOP_INPROC_MAX`
- `HXRT_PERF_NIGHTLY_PORTABLE_METAL_BYTES_MAX`
- `HXRT_PERF_NIGHTLY_PORTABLE_METAL_JSON_MAX`
- `HXRT_PERF_NIGHTLY_PORTABLE_METAL_INT64_MAX`

## How warnings are computed

Budgets (defaults):

- size: `+5%`
- runtime: `+10%`
- portable vs metal convergence:
  - `array` runtime portable/metal must stay `<= 1.08x`
  - `hot_loop_inproc` runtime portable/metal must stay `<= 1.05x`
  - `bytes` runtime portable/metal must stay `<= 1.08x`
  - `json` and `json_schema_validate` runtime portable/metal must stay `<= 1.12x`
  - `int64` runtime portable/metal must stay `<= 1.08x`

Comparison model:

- `hello`, `array`, `hot_loop`, `hot_loop_inproc`, `bytes`, `json`,
  `json_schema_validate`, and `int64`: compare **ratio vs pure Rust baseline** in the same run.
- `chat`: compare **ratio vs fastest/smallest chat profile** in the same run.

Noise policy:

- `hello` / `array`: warning checks use **size ratios only** (runtime is still reported, but not warning-gated).
  Startup-only micro cases are intentionally noisy on shared CI runners.
- `hot_loop`: warning checks use **size + runtime ratios**.
  Startup-weighted heavy-workload signal (useful for trend checks).
- `hot_loop_inproc`: warning checks use **size + runtime ratios**.
  This measures a complete process running an arithmetic batch, including startup and output; it does not isolate steady-state kernel time.
  - Runtime warning gate is currently focused on `metal` (the near-pure-Rust target profile); all profile runtime ratios are still reported.
- `hot_loop_no_hxrt`: warning checks use **size + runtime ratios**.
  - Runtime warning gate is focused on `metal` (no-hxrt mode only).
- `bytes`, `json`, `json_schema_validate`, `int64`: warning checks use **size + runtime ratios**.
  - Runtime warning gate is focused on `metal`; portable/metal convergence is tracked explicitly for these stdlib-heavy microbenches.
  - `json_schema_validate` baseline-regression comparison is warning-only until the tracked baseline
    file has a `jsonSchemaValidateOverheadRatios` group; portable/metal convergence still reuses the
    JSON-family threshold immediately.
- `chat`: warning checks use profile-spread ratios (size + runtime), not pure-Rust parity.
- PR/nightly hard failures are intentionally narrower than the warning stream:
  - `bytes` runtime ratios stay warning-only because the benchmark is most useful as a trend signal
    and can overstate scheduler/cache effects; hard gates still enforce bytes size.
  - `int64` stays warning-only until its fixture has opaque inputs and an observable result (haxe_rust-ttld).
  - `chat` stays warning-only because it is a startup-weighted example spread metric and is too sensitive to runner granularity to be a trustworthy release blocker.

This model keeps runtime warnings actionable while avoiding startup-noise churn.

Additional explicit convergence checks:

- `portable_vs_metal.arrayRuntimePortableVsMetal`
- `portable_vs_metal.hotLoopInprocRuntimePortableVsMetal`
- `portable_vs_metal.bytesRuntimePortableVsMetal`
- `portable_vs_metal.jsonRuntimePortableVsMetal`
- `portable_vs_metal.jsonSchemaValidateRuntimePortableVsMetal`
- `portable_vs_metal.int64RuntimePortableVsMetal`

These checks are emitted in `comparison.json` and `summary.md`, and they warn when
portable drifts too far from metal on the tracked convergence workloads.

## Profile vs pure Rust interpretation

When reading ratios (`x vs pure`):

- `portable`
  - Highest semantic compatibility / UX ergonomics.
  - Expected to carry the largest intentional runtime abstraction cost.
- `metal`
  - Rust-first performance profile.
  - Primary target profile for near-pure-Rust performance.
- `metal + rust_no_hxrt`
  - No-runtime constrained subset intended to measure arithmetic without portable runtime semantics; fresh compatible timing evidence is pending.
  - Tracks how close generated Rust can get when portable runtime semantics are intentionally excluded.

## Signal quality notes

- `bytes`
  - Treat this as a portable/metal convergence microbench, not a raw startup-sensitive shootout.
  - The generated portable and metal benchmark bodies are currently effectively identical, so short
    sample runs can overstate small scheduler/cache effects as profile regressions.
- `json`
  - Current overhead is a real runtime/lowering hotspot, not just benchmark noise.
  - After the earlier JSON boundary fixes, the hot path no longer pays for a full
    `serde_json::Value` rebuild on the plain parse/stringify fast path.
  - The latest runtime-side JSON pass removed avoidable string-boundary ownership churn in
    `hxrt::json` by borrowing transient string views for kind checks and only materializing owned
    `String` values when the runtime boundary actually needs them.
  - Under the current committed protocol/baseline, that dropped JSON runtime ratios materially:
    roughly `1.45x -> 1.19x` in portable and `1.41x -> 1.23x` in metal versus the pure-Rust
    baseline, with portable-vs-metal convergence moving from about `1.03x` to `0.97x`.
  - The remaining cost is now mostly runtime-shape walking and boundary construction:
    anonymous-object construction, dynamic/object/array traversal, reflection-compatible parsed
    object creation, and the outer portable string bridge that still survives at generated
    callsites.
  - Broad post-lowering clone heuristics are explicitly not the answer here; a generic AST-wide
    last-use call-arg rewrite was rejected because it produced unsound moves in serializer-heavy
    code.
  - That means future optimization work should keep targeting the `hxrt::json` boundary and
    JSON-specific lowering paths, not the benchmark harness itself and not generic optimizer sprees.
  - Contract source for this work: `docs/json-boundary-contract.md`
- `json_schema_validate`
  - This is the typed `parseValue` companion to the dynamic JSON round-trip benchmark.
  - The fixture parses JSON through `haxe.Json.parseValue`, validates object/array/string/number/bool/null
    fields into typed Haxe structures, and compares against a pure Rust `serde_json::Value` validator.
  - It now tracks the borrowed-introspection slice where generated `parseValue` code passes the
    inspected `Dynamic` by `&value` to read-only `NativeJson` / `hxrt::json` helpers instead of
    cloning it for kind/accessor checks.
  - Baseline-regression comparison remains warning-only until the checked-in baseline includes the
    `jsonSchemaValidateOverheadRatios` group.
- `hot_loop_inproc`
  - The old sample-count analysis did not detect that the handwritten workload disappeared under optimization.
  - Those ratios cannot distinguish arithmetic performance from startup and instrumentation costs.
  - The repaired fixture makes its inputs opaque and writes an independently checked checksum.
    Review optimized output and fresh samples before making a performance claim.
- `int64`
  - Since haxe_rust-88cu, `haxe.Int64` is a native Rust `i64` in both profiles, so this lane now
    compares native code with handwritten `i64`. Before that it measured the cost of the emulated
    two-`Int32` representation (about 221x).
  - The fixture still has constant inputs and no observable result (haxe_rust-ttld); until that is
    fixed, keep it in artifacts and warnings, and do not use it as a PR hard-fail gate.
- `chat`
  - Treat this as example-level profile spread visibility, not as a release-blocking microbench.
  - Keep it in artifacts and warnings, but do not use its startup-weighted spread as a PR hard-fail gate.

## Post-M27 performance posture

These historical interpretations need the hot-loop correction described above:

- `json`
  - This is the only current first-class hotspot candidate for future performance work.
  - The justified target is the `hxrt::json` boundary plus the generated lowering path that builds
    dynamic/anonymous JSON structures before round-tripping through runtime JSON helpers.
  - After the current runtime-side pass, the next justified JSON work is narrower than before:
    focus on remaining runtime-shape traversal and portable string/display churn, not on restoring
    the already-removed intermediate `serde_json::Value` fast-path tax.
  - Future work here must stay semantics-preserving and should be measured against the existing
    `comparison.json` / baseline artifact flow, not against ad-hoc one-off reruns.
- `hot_loop_inproc`
  - The optimized-away workload is new evidence that invalidates the old parity interpretation.
  - Fix and verify measurement correctness before selecting compiler optimizations from this benchmark.
- `bytes`
  - This remains an important portable-vs-metal convergence signal, but it is not justified as a
    standalone milestone right now.
  - The last warning cleared under the hardened protocol, so reopening it now would be benchmark
    churn rather than evidence-backed optimization work.
- `int64`
  - `haxe.Int64` is now a native `i64` (haxe_rust-88cu), so a near-native budget (about 1.5x) is the
    right target once the fixture has opaque inputs and an observable result (haxe_rust-ttld). Until
    then it stays warning-only.

Decision rule:

- no new broad performance tranche should start from this document alone
- the next justified performance follow-up, if any, is narrow `json` boundary work
- any compiler/runtime optimizer work must preserve portable semantics and keep using the current
  deterministic artifact policy (`current.json`, `comparison.json`, `summary.md`, and the committed
  baseline) rather than informal benchmark claims
- JSON hotspot contract: `docs/json-boundary-contract.md`

## What the current baseline shows

The committed baseline (`scripts/ci/perf/hxrt-baseline.json`) currently shows:

- Binary footprint is dominated by shared runtime payload across profiles in micro cases (roughly the same multiplier for `portable`/`metal`).
- Startup-only microcases (`hello`, `array`) fluctuate and are tracked mainly for size/regression visibility.
- Historical `hot_loop_inproc` runtime ratios are invalid evidence because the optimized baseline removed its arithmetic.
- `bytes`, `json`, and `int64` cover separate stdlib-heavy workloads; the hot-loop repair does not establish their observation or timing validity.
- Historical `hot_loop_no_hxrt` ratios also cannot support metal parity; the repaired workload needs fresh, reviewed whole-process measurements.
- JSON portable/metal convergence is now very tight, so the remaining JSON work is about shrinking
  boundary cost against pure Rust, not about profile divergence.

Interpretation:

- The runtime crate (`hxrt`) is still the largest fixed overhead source.
- Profile-level runtime differences mostly come from emitted API style and boundary/abstraction usage, not from fundamentally different runtime payloads.
- Measure any `metal` hot-loop gap with the repaired protocol before selecting optimization work.
- `metal + rust_no_hxrt` is tracked separately so runtime-free improvements are visible and regressions are caught.

## Performance targets policy

Directionally, this project targets production-grade competitiveness with pure Rust.

Current policy:

1. `metal` is the primary performance profile.
   - Stretch target for the whole-process arithmetic batch (`hot_loop_inproc` runtime ratio): `<= 1.05x` vs pure Rust.
   - Long-term target: approach `1.00x` where semantics permit.
   - If current measurements are above this target, treat that as active optimization backlog (not a reason to relax the target).
   - `metal + rust_no_hxrt` should stay at or better than regular `metal` for the same workload.
2. `portable` accepts a larger tradeoff in exchange for Haxe UX and semantic portability.
   - Runtime/size deltas are explicitly tracked and should not regress without intent.
3. Any runtime abstraction cost that can be removed without semantic break should be treated as optimization backlog.

These are strategic targets; CI gate mode determines whether a given run enforces hard failures (`pr`/`nightly`) or warnings-only (`soft`).

## Commands

Run benchmark (compare mode):

```bash
npm run test:perf:hxrt
```

Run benchmark with explicit hard-gate modes:

```bash
HXRT_PERF_HOT_LOOP_INPROC_RUNS=60 HXRT_PERF_HOT_LOOP_NO_HXRT_INPROC_RUNS=60 bash scripts/ci/perf-hxrt-overhead.sh --gate-mode pr
HXRT_PERF_HOT_LOOP_INPROC_RUNS=60 HXRT_PERF_HOT_LOOP_NO_HXRT_INPROC_RUNS=60 bash scripts/ci/perf-hxrt-overhead.sh --gate-mode nightly
```

Regenerate baseline file:

```bash
npm run test:perf:hxrt:update-baseline
```

Compile-time report (haxe_rust-jdio; report only, no thresholds):

```bash
npm run perf:compile-time        # hello and the particles benchmark, about a minute
npm run perf:compile-time:full   # also ../codex-hxrust's app-protocol harness, about 25 minutes
```

For each target it reports the median and median absolute deviation of Haxe cold generation, Haxe
generation through a warm compile server after an edit, the first Cargo debug build, and the
incremental Cargo build after an edit, plus the generated Rust line count. The codex target is the
app-protocol harness (about 20,000 lines of generated Rust) with codex's `rust_nested_modules`; codex
itself runs `cargo check` where this report runs `cargo build`.

- Both edits are best cases: a comment appended to the main Haxe module, and a comment appended to the
  generated `main.rs`.
- Through the compile server, each request still generates Rust for the whole program (the library sets
  `-D reflaxe.disallow_build_cache_check`). The server saves only Haxe's parsing and typing, so the warm
  number stays close to the cold one when generation dominates.
- Haxe timings include the lix `haxe` shim's startup.
- Every run uses a private temporary copy with this checkout's lix scope, and Haxe runs from the copy's
  root like a real project. The compile server it starts is always stopped, also on Ctrl-C.
- Options: `--targets a,b|all`, `--samples N` (default 5 per target, 3 for codex), `--cargo-samples N`
  (default 3), and `--out-dir D` (default `.cache/compile-time`). Output: `report.{json,md}`.
- Machine load changes wall-clock numbers, so compare runs from the same machine and state.

Baseline file:

- `scripts/ci/perf/hxrt-baseline.json`

Optional convergence budget overrides:

- `HXRT_PERF_PORTABLE_METAL_ARRAY_MAX` (default `1.08`)
- `HXRT_PERF_PORTABLE_METAL_HOT_LOOP_INPROC_MAX` (default `1.05`)
- `HXRT_PERF_PORTABLE_METAL_BYTES_MAX` (default `1.08`)
- `HXRT_PERF_PORTABLE_METAL_JSON_MAX` (default `1.12`)
- `HXRT_PERF_PORTABLE_METAL_INT64_MAX` (default `1.08`)

Hard-gate override families:

- PR gate: `HXRT_PERF_PR_*`
- nightly gate: `HXRT_PERF_NIGHTLY_*`

## CI integration

Current workflow wiring:

- PR/main CI (`.github/workflows/ci.yml`):
  - `HXRT_PERF_HOT_LOOP_INPROC_RUNS=60 HXRT_PERF_HOT_LOOP_NO_HXRT_INPROC_RUNS=60 bash scripts/ci/perf-hxrt-overhead.sh --gate-mode pr`
- Weekly evidence (`.github/workflows/weekly-ci-evidence.yml`):
  - `HXRT_PERF_GATE_MODE=nightly HXRT_PERF_HOT_LOOP_INPROC_RUNS=60 HXRT_PERF_HOT_LOOP_NO_HXRT_INPROC_RUNS=60 bash scripts/ci/local.sh`

Outputs are emitted in all three places:

1. GitHub log warnings (`::warning::`)
2. step summary (`$GITHUB_STEP_SUMMARY`)
3. artifact files under `.cache/perf-hxrt/results`

Primary files:

- `current.json` (full current run)
- `comparison.json` (warning + hard-fail gate decisions)
- `raw_metrics.tsv` (flat metrics table)
- `summary.md` (human-readable report, including metal target tracking status for `hot_loop_inproc`)
- `failures.txt` (hard-fail gate violations, if any)

## Updating the baseline safely

1. Run `npm run test:perf:hxrt:update-baseline`.
2. Run `npm run test:perf:hxrt` once to confirm compare mode is stable.
3. Commit `scripts/ci/perf/hxrt-baseline.json` with an explanation in the commit message.

Only update the baseline when you intentionally change runtime/perf expectations, not to hide regressions.
