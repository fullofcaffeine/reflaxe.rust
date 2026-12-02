<p align="center">
  <img src="assets/haxe.rust-logo.png" alt="reflaxe.rust logo" width="360" />
</p>

# reflaxe.rust

[![Latest Release](https://img.shields.io/github/v/release/fullofcaffeine/reflaxe.rust?display_name=tag)](https://github.com/fullofcaffeine/reflaxe.rust/releases/latest)
[![CI](https://github.com/fullofcaffeine/reflaxe.rust/actions/workflows/ci.yml/badge.svg)](https://github.com/fullofcaffeine/reflaxe.rust/actions/workflows/ci.yml)

`reflaxe.rust` compiles [Haxe](https://haxe.org) 4.3.7 code to Rust. It is a compiler target built on
[Reflaxe](https://github.com/SomeRanDev/reflaxe).

- **What it produces:** an ordinary Cargo project with Rust source that you can read. Cargo then
  builds a native binary from it.
- **Who it is for:** Haxe teams that want native Rust binaries and Rust crates, and Rust-aware teams
  that want to write typed Haxe against Rust-first APIs.
- **How mature it is:** pre-1.0. It is usable in production only on the paths that your own
  application tests. See [Maturity](#maturity).
- **Fastest first run:** three commands, in [Quick start](#quick-start).

This README describes the `main` branch. A published release can be older; the
[releases page](https://github.com/fullofcaffeine/reflaxe.rust/releases) lists what each one contains.

## Maturity

Release policy and maturity are documented in [SemVer And Release Posture](docs/semver-release-posture.md);
the exact current version is the latest immutable GitHub Release tag.

The repository has broad compile coverage, but runtime proof varies by operation. The generated
evidence report tracks `603` portable operations. Executable tests prove `73`, while `528` still
lack required proof and `2` remain explicit exclusions. Read the exact counts and proof classes in
the [semantic confidence summary](docs/semantic-confidence-summary.md).

Use `reflaxe.rust` for controlled production only on paths that your application tests. Do not treat
compile coverage as proof that every Haxe, standard-library, or system operation behaves identically
on every platform. If your application uses networking, TLS, databases, processes, or threads, add
application-specific smoke tests for those paths.

- Portable core `Sys` and standard-stream failures are Haxe-catchable on the validated path.
- `Sys.cpuTime` stays experimental because wall time is not CPU time.
- `Sys.putEnv` stays experimental outside a proven single-threaded startup boundary on non-Windows
  hosts.

The independent 2026-07-13 review rates bounded production `READY_WITH_BOUNDED_SCOPE`. It rates
stable `1.0` `NOT_READY`. The verified findings and narrow closure program are recorded in the
[production-readiness audit disposition](docs/production-readiness-audit-2026-07-13.md).
To evaluate production use, read the [Production Readiness guide](docs/production-readiness.md) and
then the [feature support matrix](docs/feature-support-matrix.md).

<!-- BEGIN GENERATED ARCHITECTURE CAPABILITY SUMMARY -->
Architecture-claim status: **3 closed**, **7 qualified**, **1 open**.
The implemented architecture disproves the old claim that a usable Haxe-to-Rust backend is impossible without either a tracing GC or lifetime annotations everywhere, but the evidence still supports bounded, qualified claims rather than universal parity.
Review the exact evidence, exclusions, and blocking Beads in the [generated architecture capability claims](docs/architecture-capability.md); this summary does not authorize stable 1.0 or an unqualified “all Haxe to handwritten-quality Rust” claim.
<!-- END GENERATED ARCHITECTURE CAPABILITY SUMMARY -->

## Quick start

You need Node.js `>=22.14 <23` with npm, Rust `1.96.0` or newer with Cargo, and Git. The Haxe
toolchain is pinned through lix and installed by `npm install`. `rust-toolchain.toml` makes Rust
`1.96.0` the repository default; release automation separately pins its reviewed patch toolchain.
See the [Rust toolchain policy](docs/rust-toolchain-policy.md).

From a checkout of this repository:

```bash
npm install
cd examples/hello
npx haxe compile.hxml && (cd out && cargo run -q)
```

The program prints `hi`. The generated Cargo project is in `examples/hello/out`.

Next steps:

- Plain-language tour: [Start Here guide](docs/start-here.md).
- Common first questions (garbage collection, memory, runtime cost, interop): [FAQ](docs/faq.md).
- Use the compiler in an existing app: [Install via lix](docs/install-via-lix.md).
- Check your checkout: `npm test` runs the snapshot tests. `npm run test:all` runs the full local
  harness, which takes much longer. GitHub Actions runs the same harness split into parallel jobs.

## Start a new project

```bash
npm run dev:new-project -- ./my_haxe_rust_app
cd my_haxe_rust_app
cargo hx run
```

The command copies the starter template (`templates/basic`). The new project contains:

- `cargo hx run`, `cargo hx test`, and `cargo hx build --release`: one compile and Cargo cycle.
- `cargo hx dev`: compile and run again on each change (see [Development loop](#development-loop)).
- `bash scripts/dev/check-guards.sh`: checks for local paths and security wiring, and runs a gitleaks
  scan when gitleaks is installed.
- `bash scripts/install-git-hooks.sh`: installs the pre-commit checks.

Notes:

- `cargo hx` calls `haxe` from your `PATH`. Set `HAXE_BIN` or pass `--haxe-bin` to use a different one.
- A project created inside this checkout uses the checkout's Haxe setup. For a project anywhere else,
  first follow the setup section of the generated `README.md` or [Install via lix](docs/install-via-lix.md).
- `cargo hx test` finds methods marked `@:rustTest` below the main class source root. The app does
  not need a fake call to keep a test class reachable, and ordinary builds leave these test modules
  out. See [Haxe-authored Rust tests](docs/haxe-rust-tests.md).
- For an application, keep the generated `Cargo.lock` under version control and pass
  `-D rust_cargo_locked` in CI and release builds. Generated manifests use Cargo resolver 3 to prefer
  dependencies that work with the declared Rust floor. The committed lock file keeps that reviewed
  resolution reproducible.

The full generated-app loop is in [Workflow](docs/workflow.md#new-project-scaffold--task-hxmls).

## What you get

- **Two profiles.** `portable` (the default) keeps Haxe behavior. `metal` adds Rust-first APIs and
  stricter rules for performance-critical code. See [Pick your profile](#pick-your-profile).
- **A runtime only where Haxe needs one.** The compiler decides as much as it can at compile time.
  The runtime crate `hxrt` covers what Rust has no direct equivalent for: `Dynamic`, reflection,
  exceptions, object identity, anonymous records, `null`, and platform APIs. In `metal`,
  `-D rust_no_hxrt` builds without it and fails if the output still needs it. See the
  [FAQ](docs/faq.md#how-does-memory-management-work).
- **Only the code you use.** Haxe's dead-code elimination also removes unused parts of this target's
  standard library. Hello world emits two Rust modules instead of about thirty. See the
  [FAQ](docs/faq.md#why-does-my-generated-crate-leave-out-standard-library-code-i-did-not-use).
- **Plain Rust structs for small values.** An immutable `final class` marked `@:rustStruct` becomes a
  Rust `Copy` struct with no allocation and no lock. This is experimental and has strict rules. See
  [Value structs](docs/value-structs.md).
- **Plain `Vec` for local arrays.** A local `Array<T>` that never gets a second name is stored as a
  Rust `Vec<T>`. Every other array stays a shared Haxe array. See
  [Array semantics](docs/array.md#local-arrays-stored-as-a-plain-vec).
- **Haxe `Int` arithmetic in every build.** `Int` wraps on overflow in debug builds too, as on other
  Haxe targets. See [Operators](docs/operators.md).
- **Native Rust types where the meaning matches.** For example, the admitted `Option` and `Result`
  surfaces of `reflaxe.std` compile to Rust `Option` and `Result`. That shared package is not
  bundled with this library yet. See [Portable near-native guidance](docs/portable-near-native-guidance.md).
- **Typed access to Rust.** Bind Rust code with `extern` classes, add crates with `@:rustCargo`, and
  use the typed `rust.*` modules for files, processes, TCP, and UDP in `metal`. See the
  [Interop guide](docs/interop.md) and the
  [Metal systems facades roadmap](docs/metal-systems-facades-roadmap.md).
- **A map from Rust back to Haxe.** Every generated crate includes `rust-source-map.json`, which ties
  generated Rust bytes to Haxe source positions. Rust compiler errors are not yet rewritten into
  Haxe errors. See [Rust-to-Haxe source maps](docs/rust-source-maps.md).

Per-feature behavior (strings, iterators, generics, anonymous records, reflection, threads, async) is
in the [Documentation Index](docs/index.md) and the [feature support matrix](docs/feature-support-matrix.md).

## Performance

Speed depends on which Haxe features a program uses.

- Typed arithmetic, `@:rustStruct` values, and local arrays stored as `Vec` compile to plain Rust.
- An ordinary class instance is a shared, locked reference with its own heap allocation, because Haxe
  classes have reference semantics. A shared array takes a lock on each element access. `Dynamic`,
  reflection, and exceptions also go through the runtime.
- `haxe.Int64` is a native Rust `i64`.

Current measurements, as a ratio of generated-program time to handwritten Rust time:

| Workload | Result | Where it was measured |
| --- | --- | --- |
| Integer hot loop | about 1.0x | committed baseline |
| `haxe.io.Bytes` reads and writes | about 1.0x | committed baseline |
| `haxe.Json` parse and stringify | about 1.5x `serde_json` | committed baseline |
| JSON parse plus typed validation | about 3.1x to 3.3x | committed baseline |
| `haxe.Int64` arithmetic | about 1.0x native `i64` (221x before `Int64` became a native `i64`) | one developer machine, an observable variant of the `int64` lane (the lane itself is haxe_rust-ttld) |
| Particles with a `@:rustStruct` vector in a local array | about 1.0x to 1.6x idiomatic Rust across runs (24x before the `Vec` change) | one developer machine |
| Particles with an ordinary class vector | about 2.2x to 2.5x a handwritten `Rc<RefCell<..>>` model | one developer machine |

Limits of these numbers:

- They are small benchmarks. There is no measurement of a large application.
- Each timing covers the whole process, including startup and output. In a run of a few
  milliseconds, startup is a visible share, so the ratio understates the difference in the loop.
- The particles results are report-only. No CI gate checks them, and they are not in the committed
  baseline; the latest run is recorded in [HXRT overhead benchmarks](docs/perf-hxrt-overhead.md).
- Ratios recorded before the hot-loop benchmark was repaired are not valid: the optimizer had removed
  the handwritten workload. The current baseline uses the repaired workload. Read the
  [performance evidence limit](docs/perf-hxrt-overhead.md#current-evidence-limit) before you rely on
  the hot-loop result.

Compile time: generating Rust for a large program (about 20,000 generated lines) went from several
minutes to about 19 seconds on one machine. Hello world generates in under two seconds. `npm run
perf:compile-time` measures Haxe generation and Cargo build times; `npm run perf:compile-time:full`
adds the large program and needs a sibling `codex-hxrust` checkout.

Protocol, cases, and gates: [HXRT overhead benchmarks](docs/perf-hxrt-overhead.md) and the
[Consumer runtime benchmark corpus](docs/consumer-runtime-benchmark-corpus.md).

## Pick your profile

Select a profile with `-D reflaxe_rust_profile=portable|metal`.

| Profile | Best for | What you get |
| --- | --- | --- |
| `portable` (default) | Haxe-first teams | Haxe behavior and code that stays portable to other Haxe targets |
| `metal` | Rust-aware teams and performance-critical paths | Rust-first APIs (`rust.*`), stricter boundary rules, and the option to build without the runtime |

Rules of thumb:

- Start in `portable`. Add `metal` only where the app needs Rust-first APIs, stricter boundaries, or
  measured hot-path work.
- In `portable`, use the shipped `haxe.*` and `sys.*` APIs. `sys.io.File`, `sys.io.Process`, and
  `sys.net.Socket` keep Haxe behavior and may use `hxrt`.
- In `metal`, use `rust.*` types when the source itself should be Rust-native. For example,
  `rust.Vec.of([a, b])` emits `vec![a, b]` without a Haxe `Array`, and `Borrow.withRef` /
  `Borrow.withMut` give scoped borrowed views that the compiler checks before it emits Rust.
- If you must write awkward Haxe only to get good Rust output, report it. That is a compiler gap.

Read more: [Profiles](docs/profiles.md), [Metal profile](docs/metal-profile.md),
[Portable vs metal authoring](docs/portable-vs-metal-authoring.md),
[Extern and lifetime-island cookbook](docs/extern-lifetime-island-cookbook.md),
[RAII guard and lifetime-island rules](docs/raii-guard-lifetime-islands.md),
[Lifetime encoding design](docs/lifetime-encoding.md), and the
[migration guide for the removed `rusty` profile](docs/rusty-profile.md).

## Development loop

`cargo hx dev` watches the project, compiles on each change, and runs the result. It needs
[`watchexec`](https://github.com/watchexec/watchexec): `brew install watchexec` or
`cargo install watchexec-cli`.

```bash
cd examples/hello    # or the folder of your own project
cargo hx dev
```

- `cargo hx dev --mode test` runs the tests on each change.
- `cargo hx dev --once` runs one cycle and does not need `watchexec`.
- Watch mode starts its own Haxe compile server and stops it on exit. The server saves Haxe's
  parsing and typing. Each compile still generates Rust for the whole program. Pass
  `--no-haxe-server` to compile without the server.

More options: [Dev Watcher guide](docs/dev-watcher.md).

## Examples

- [hello](examples/hello): smallest portable program; use it to check your toolchain
- [chat_loopback](examples/chat_loopback): the main example, built in both profiles
- [profile_storyboard](examples/profile_storyboard): one small app written in each profile's style, with `@:rustTest`
- [metal_first_dataflow](examples/metal_first_dataflow): metal reference with `Result`, `Option`, and `Vec`
- [metal_native_net](examples/metal_native_net): metal TCP and UDP loopback without `hxrt`
- [bytes_ops](examples/bytes_ops): `haxe.io.Bytes` and Haxe-authored tests
- [async_retry_pipeline](examples/async_retry_pipeline), [classes](examples/classes),
  [serde_json](examples/serde_json), [tui_todo](examples/tui_todo)
- System APIs: [sys_file_io](examples/sys_file_io), [sys_net_loopback](examples/sys_net_loopback),
  [sys_process](examples/sys_process), [sys_thread_smoke](examples/sys_thread_smoke),
  [thread_pool_smoke](examples/thread_pool_smoke)

What each example covers: [Examples Matrix](docs/examples-matrix.md).

## Commands for work on the compiler

| Task | Command |
| --- | --- |
| Snapshot tests | `npm test` |
| Full local harness, same as CI | `npm run test:all` |
| Remove generated files | `npm run clean:artifacts:all` |
| Upstream standard-library sweep | `bash test/run-upstream-stdlib-sweep.sh` |
| Starter template smoke test | `bash scripts/ci/template-smoke.sh` |
| Smoke subset that is safe on Windows | `bash scripts/ci/windows-smoke.sh` |
| Runtime overhead benchmark with warnings | `bash scripts/ci/perf-hxrt-overhead.sh` |
| Compile-time report | `npm run perf:compile-time` |
| Metal policy guards | `npm run test:metal-idiom` and `npm run guard:native-facade-manifest` |
| Test against the sibling `codex-hxrust` app (skips when it is absent) | `npm run test:codex-hxrust` |
| Refresh or check the tracker-backed status docs | `npm run docs:sync:progress` / `npm run docs:check:progress` |
| Refresh the generated summary in this README | `npm run docs:sync:architecture-capability` |

## Common defines

- `-D rust_output=out`: output directory for the generated Cargo project
- `-D reflaxe_rust_profile=portable|metal`: select the profile
- `-D rust_no_build` (alias `-D rust_codegen_only`): generate Rust and skip the Cargo build
- `-D rust_build_release` (alias `-D rust_release`): release build
- `-D rust_target=<triple>`: pass a target triple to Cargo
- `-D rust_cargo_locked`: pass `--locked` to Cargo
- `-D rust_async`: enable the experimental async/await preview; see the [Async/Await guide](docs/async-await.md)
- `-D rustfmt`: run `cargo fmt` on the output (best effort; it invalidates `rust-source-map.json`)

Full list: [Defines reference](docs/defines-reference.md).

## Rust interop

Preferred order:

1. Pure Haxe with the standard library and runtime APIs.
2. Typed externs and metadata (`@:native`, `@:rustCargo`, `@:rustExtraSrc`).
3. Framework wrappers around hand-written Rust modules.

Application code should not emit raw Rust with `__rust__`. It is a last resort for framework code,
and the examples and snapshot tests fail when they use it. See the [Interop guide](docs/interop.md).

Hand-written Rust helpers under `std/rust/native/*.rs` follow the
[Native facade helper policy](docs/native-facade-policy.md) and are listed in its
[manifest](docs/native-facade-manifest.json). A Rust crate that Haxe metadata adds to a build is
covered by the [Support-crate facility](docs/support-crate-facility.md), which is implemented on
Apple Silicon macOS only.

## Status and project docs

- Release posture: [Semver and release posture](docs/semver-release-posture.md)
- Readiness tracker: [Compiler Progress Tracker](docs/progress-tracker.md)
- Ongoing validation: [Weekly CI Evidence](docs/weekly-ci-evidence.md) and
  [CI supply-chain security](docs/ci-supply-chain-security.md)
- System-API regressions across platforms: [Cross-Platform Watchlist](docs/sys-regression-watchlist.md)
- Release process: [Release docs](docs/release.md)
- Everything else: [Documentation Index](docs/index.md)

Historical records, not the current posture: [GA decision record](docs/ga-decision-record.md),
[GA caveat classification](docs/ga-caveat-classification.md), and [Road to 1.0](docs/road-to-1.0.md).
