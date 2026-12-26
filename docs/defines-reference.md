# Defines Reference (`-D ...`)

This page is a practical reference for the most relevant compiler defines.
The exhaustive machine-checked define inventory and compatibility class for every discovered
control live in the [public compatibility manifest](public-compatibility-manifest.json).

## Core output and build

- `rust_output=<dir>`
  - Required for Rust generation. Also acts as the stable signal that Rust target compilation is active.
- `rust_crate=<name>`
  - Override the generated Cargo package name.
  - Use 1 to 64 lowercase ASCII letters, digits, hyphens, or underscores.
  - Start with a letter and end with a letter or digit. The compiler rejects invalid names before it changes generated output.
- `rust_no_build` or `rust_codegen_only`
  - Generate Rust only; skip Cargo invocation.
- `reflaxe_rust_phase_times`
  - Print the compiler's CPU time per phase to stderr at the end of generation: Haxe startup and
    typing, Reflaxe's preparation, representation analysis, compiling each class and enum, the end
    checks, and writing output. Use it to find where compile time goes; it does not change output.
    The accumulated `Haxe module list` row counts reads of the declarations left after dead-code
    elimination. Expect one read per request, including on a warm server.
    The class and enum emission rows count rule evaluations. Their sum should match the number
    of distinct decisions, including queries about types that were present before elimination.
    Checking a class as the entry point is separate from checking it as an ordinary class.
    An extern and a concrete type sharing a native name also count separately.
    Through a compile server, the first row also includes the CPU time of the server's earlier requests.
    A compile-server request does not show the server's stderr, so `-D reflaxe_rust_phase_times=<file>`
    writes the table to that file instead, replacing it. The table's second line names the garbage
    collector settings in effect (see `reflaxe_rust_gc`).
- `reflaxe_rust_gc`
  - By default, the compiler leaves the Haxe process's garbage collector unchanged. The same applies
    with `-D reflaxe_rust_gc=off`. On Haxe 4.3.7 the usual starting values are a minor heap of 256k
    words (2 MiB) and `space_overhead` 120.
  - To speed up compilation, pass `-D reflaxe_rust_gc`. Before typing, the compiler raises the minor
    heap to at least 4M words (32 MiB) and `space_overhead` to at least 200. It preserves larger
    values, including those set with `OCAMLRUNPARAM`.
  - For measurements, `-D reflaxe_rust_gc=<minor heap words>,<space overhead>` sets both values
    explicitly. Use positive decimal integers up to 2^28 words and 10000 respectively. Other values
    such as `4M,200` stop the compile with an error. OCaml may round the heap size or raise it to its
    minimum of 2048 words. The phase-times report shows the values in effect.
  - On a compile server, later requests inherit the settings, including requests for other projects.
    Omitting the define or using `off` keeps the current settings. Restart the server to restore its
    initial settings.
  - Leave tuning off on hosts with limited virtual address space. OCaml 5 can reserve about 4 GiB
    across all possible domains for a 4M-word heap. With `ulimit -v` or `RLIMIT_AS` below about
    5 GiB, the process can abort with "Not enough heap memory to reserve minor heaps".
  - In measurements on 2026-12-10 with Haxe 4.3.7 on an Apple M2 Pro, enabling the 4M-word setting
    cut the server's first-compile instructions by 5–7% and CPU time by 9–17% (hello 19.4 →
    18.1 billion, particles 18.4 → 17.1 billion, codex-hxrust 111.2 → 105.7 billion). A warm codex-hxrust
    request used 3.5% fewer, and 12 requests on one server 3% fewer. Peak memory moved by less than
    100 MB in these runs. Small programs used up to about 100 MB more (particles 336 → 435 MB). The codex-hxrust
    compile went from 507 to 445 MB and did not grow over the 12 requests. The output was the same.
- `reflaxe_rust_facts_log`
  - Write `facts_read_log.txt` in the generated crate root. For each lowered class and enum it lists the
    questions about the rest of the program that its Rust depended on, with the answers (for example
    whether another module subclasses it). Use it to see why a file changed after an edit elsewhere.
    It does not change the generated Rust; `npm run test:facts-read-log` checks that. One sorted
    `unit<TAB>question<TAB>key<TAB>answer` line per entry; a review aid, not a stable schema.
- `reflaxe_rust_retyped_log`
  - Write `retyped_log.txt` in the generated crate root: one line per class or enum that Haxe typed in
    this compilation (`class:pack.Name`, `enum:pack.Name`). A compile server request lists the edited
    modules and the modules that depend on them. Lowered types the build hook cannot see (`@:generic`
    instances, std types loaded before the initialization macro) are listed on every request, marked
    `not tracked`. With
    `reflaxe_rust_facts_log`, each unit's read log also names the file it writes (`output-file`), so a
    changed file can be traced to its unit. `npm run test:incremental-explain` uses both. A review aid,
    not a stable schema; it adds a build hook to every type, so do not use it for real builds.
- `reflaxe_rust_effect_ledger_log`
  - Write `effect_ledger.txt` in the generated crate root. For each lowered class, enum, typedef and
    abstract it lists what its lowering and printing left for the end of the compilation: the module
    paths it uses, optimizer counters, raw-expression counts, owned local arrays, emitted value structs,
    compiler-generated Dynamic boxes, uses of saved Dynamic crossing actions, the main class, the file
    it writes, that file's length, SHA-256 and source-map entry (shown as its size and an MD5
    prefix), and the warnings the unit raised. Those are kept per unit so incremental generation can reuse a unit without lowering it (`docs/incremental-generation.md`, step 8d). It does not change the
    generated Rust.
    `npm run test:effect-ledger` checks it. One sorted `unit<TAB>kind<TAB>key<TAB>count-or-value` line
    per entry; a review aid, not a stable schema.
- `reflaxe_rust_effect_ledger_forget=<kind>`
  - Test-only. Drop every effect of one kind (for example `used-module`), so a test can show which output
    reads it. The output is wrong on purpose; never use it for real builds.
- `reflaxe_rust_facts_answer_mutate=<question>`
  - Test-only. With `reflaxe_rust_facts_log`, the compiler re-asks every recorded read by its key at the
    end of the compilation and stops on a different answer. This define changes the answers of one
    question (for example `shape`) during that check, so a test can show the question is compared.
- `reflaxe_rust_facts_no_memo`
  - Test-only. The compiler's shared caches that save whole-program reads with their values (see
    `docs/incremental-generation.md`, memo frames) compute every value again instead of answering from
    the cache. The output must not change, and with `reflaxe_rust_facts_log` the log must not either;
    `test/scripts/module-order-independence.test.js` checks both. Slower; never use it for real builds.
- `reflaxe_rust_incremental`
  - Through a compile server (`haxe --wait`), reuse the generated Rust of every class and enum that did not
    change: Haxe did not type it again, every whole-program answer its lowering read is the same, and the
    Dynamic crossings and owned arrays it uses still exist. A reused unit is neither lowered nor printed;
    its saved file, effects, reads and warnings are used, so the output and every message equal a cold
    compile's. The main class is always lowered. Start-up passes are reused the same way: a class or enum
    Haxe did not type again, whose pass read the same answers, is not analyzed again by representation
    analysis (step 9c), checked again for borrow regions, or scanned again for crate-visible field keys
    and Dynamic field names (step 9b).
    This is step 10a-4 of `docs/incremental-generation.md`
    and is opt-in while it is new; `reflaxe_rust_incremental_check` runs the same checks without reusing.
    It records every lowered unit's reads, which costs some time. A different define set, different
    arguments or class paths, or an edit to the compiler's own source empties the saved units. Haxe's
    experimental `Retype` module check policy is not supported.
- `reflaxe_rust_incremental_check`
  - Through a compile server (`haxe --wait`), keep each class's and enum's generated Rust between requests
    and check it: before lowering, the compiler decides which saved units still hold (Haxe did not type
    them again, every whole-program answer they read is the same, and the Dynamic crossings and owned
    arrays they use still exist); after writing the output, it compares each of those with what it
    generated again and stops with an internal compiler error on a difference. It checks the saved
    representation analysis summaries the same way, against a fresh scan. Nothing is reused, so the
    output is always freshly generated; this is step 10a-3 of `docs/incremental-generation.md`, and it
    wins over `reflaxe_rust_incremental` when both are given. It
    records every unit's reads, so requests are slower. A request without this define, a different define
    set, different arguments or class paths, or an edit to the compiler's own source empties the saved
    units.
- `reflaxe_rust_force_late_struct_rejection=<pack.Name>`
  - Test-only. While inference still accepts the named class as a value struct, its own representation
    analysis scan reports a late rejection of it, so the inference loop runs its second pass. No known
    program reaches that pass otherwise; `test/scripts/incremental-explain.test.js` uses it to test saved
    analysis summaries across passes (step 9c). Never use it for real builds.
- `reflaxe_rust_startup_split_check`
  - Test-only. Value-struct inference walks each class's bodies on its own and replays the results in
    class order (step 9b); with this define it also walks them the earlier way, as one walk over every
    class, and stops with an internal compiler error when the two disagree.
    `test/scripts/struct-inference-split.test.js` uses it. The value `fault` drops one result of the
    split walk, so a test can show that the comparison fails. Never use it for real builds.
- `reflaxe_rust_incremental_check_tamper`
  - Test-only. With `reflaxe_rust_incremental_check`, change the saved text of the first unit that still
    holds, so a test can show that the check stops the request.
- `reflaxe_rust_incremental_log`
  - With `reflaxe_rust_incremental` or `reflaxe_rust_incremental_check`, write `incremental_log.txt` in the
    generated crate root: one sorted `unit<TAB>verdict` line per generated class and enum. The verdict is
    `reused`, `reusable` (under the check), `re-typed`,
    `no entry`, `main`, `shared file`, `not tracked`, or the read or crossing that no longer holds. Lines
    for the saved results of start-up passes start with the pass's name: `analysis:` for representation
    analysis (step 9c), and `borrow:` for the borrow-region check, `visible:` for crate-visible field keys,
    `dynamic-use:` for the Dynamic field-name scan, `after-typing:` for the support-crate requests and
    no-hxrt operations read after typing, `reserved:` for the reserved-metadata check, `structs:` for
    each class's value-struct body walk, and `send-sync:` for the send-sync check (step 9b). A
    review aid, not a stable schema.
- `reflaxe_rust_representation_split_check`
  - Test-only. Representation analysis scans each class, abstract implementation and enum on its own
    and merges the results. With this define the compiler also runs the same scan unsplit, with one
    shared state for the whole program as before. It stops with an internal compiler error if the two
    results differ, and prints one `[representation-split-check] identical: ...` line with what the
    merge combined. Step 9a of `docs/incremental-generation.md`; `npm run test:representation-split`
    uses it. It doubles the analysis time.
- `reflaxe_rust_reverse_module_order`
  - Test-only. Reverse Haxe's module list in the order classes and enums are lowered in and in every
    scan of `Context.getAllModuleTypes()`, and print one line saying so to stderr. The output
    must not change; `npm run test:module-order` checks that. Incremental generation under the compile
    server will lower only the modules an edit re-typed, which needs this (but also needs the effects
    of reused modules replayed, which this define does not test).
- `rust_build_release` or `rust_release`
  - Use release build mode (`cargo build --release`).
- `rust_test_build`
  - Discover otherwise unreferenced `@:rustTest` methods below the main class's source root.
  - `cargo hx test` and watcher test mode supply this define automatically. Use it only for test
    generation so ordinary builds do not retain test-only modules.
- `rust_target=<triple>`
  - Pass Cargo target triple.
- `rust_no_gitignore`
  - Do not emit generated crate `.gitignore`.
- `rustfmt`
  - Run `cargo fmt` after code generation (best effort).
- `rust_deny_warnings`
  - Emit crate-level deny warnings for generated Rust.
- `rust_forbid_unsafe`
  - Emit `#![forbid(unsafe_code)]` in the generated crate root.
  - Use it when the complete crate, including copied native helpers, must contain only safe Rust.
  - Do not use it for a reviewed native facade that must contain a small `unsafe` implementation.
- `rust_nested_modules`
  - Emit generated Haxe package/type modules under nested Rust source directories
    (`foo.bar.Baz` -> `src/foo/bar/baz.rs`) instead of one flat `foo_bar_baz.rs` file.
  - Generated references use canonical nested paths such as `crate::foo::bar::baz::Baz`.
  - Root alias modules are still emitted as a compatibility bridge for handwritten extra Rust or
    raw snippets that refer to the older `crate::<flat_module>::...` shape.
  - Two declarations must not lower to the same module path. Rust keywords get a trailing `_`, so
    `app.Box` and `app.Box_` both become `app/box_.rs`; snake case makes root-package `FooBar` and
    `Foo_bar` both `foo_bar.rs`. The build stops with `HXRS-GENERATED-MODULE-PATH-CONFLICT` naming
    both; rename one of them. Packaged pairs whose flat names also match (`app.FooBar` and
    `app.Foo_bar`) stop earlier with `HXRS-CARGO-CRATE-IDENTITY-CONFLICT`.
  - In both module layouts, two declarations must not be written to the same generated file. This
    happens when `@:native` gives a class the name of another one (`a.Bar` with `@:native("Foo")`
    beside a root-package `Foo` makes two `src/foo.rs`), or when a root-package class is named
    `Main` while another class is the main class (the main class is always written to
    `src/main.rs`). The build stops with the same `HXRS-GENERATED-MODULE-PATH-CONFLICT` before any
    file is written, naming both declarations (and the `@:native` path when there is one); rename one
    of them or change its `@:native` path. Before this check, the second file silently replaced the
    first and the generated crate did not build.

## Contracts and semantics

- `reflaxe_rust_profile=portable|metal`
  - Main profile switch.
- `rust_async`
  - Enable the experimental async/await preview (`rust.async.Future`, `rust.async.Async.*`).
  - Requires `reflaxe_rust_profile=metal`.
  - The surface is typed and codegen-backed but excluded from stable-major admission until task
    failure, cancellation/join/drop, shutdown/resource release, bounded-worker, nested-runtime, and
    adapter-isolation semantics are owned. See `docs/async-contract.md`, `docs/async-await.md`, and
    `docs/concurrency-posture.md`.
- `rust_async_preview`
  - Removed legacy define retained only as a migration error trigger.
  - The compiler reports an explicit error and instructs to use `rust_async`.
- `rust_string_nullable`
  - Force nullable string representation.
- `rust_string_non_nullable`
  - Force legacy non-null Rust `String` representation.
  - In `metal`, this implies strict non-null string semantics:
    `String` cannot be `null`; prefer `Null<String>` for nullable values.
- `rust_no_upstream_std`
  - Do not generate Rust for modules of Haxe's own standard library. By default the compiler generates the
    ones that the program uses, such as `Xml` or `haxe.Template`.
  - `rust_no_hxrt` turns this on as well, unless `rust_emit_upstream_std` is set.
- `rust_emit_upstream_std`
  - Generate the used modules of Haxe's own standard library even with `rust_no_hxrt`.
- `rust_allow_unresolved_monomorph_dynamic`
  - Escape hatch for metal that lets a type which Haxe left open become `Dynamic`. Portable always does this,
    because such a value is only null or an empty array.
  - Not allowed in `metal` clean mode (unless fallback is explicitly enabled).
- `rust_allow_unmapped_coretype_dynamic`
  - Escape hatch that allows unmapped `@:coreType` values to degrade to `Dynamic`.
  - Not allowed in `metal` clean mode (unless fallback is explicitly enabled).
- `rust_warn_unresolved_monomorph_std`
  - Re-enable unresolved monomorph warnings for framework/upstream std internals.
- `rust_warn_unmapped_coretype_std`
  - Re-enable unmapped `@:coreType` fallback warnings for framework/upstream std internals.
- `rust_debug_string_types`
  - Debug define for string type diagnostics.
- `rust_idiomatic`
  - Removed legacy alias define. Use `-D reflaxe_rust_profile=portable`.
- `rust_metal`
  - Removed legacy alias define. Use `-D reflaxe_rust_profile=metal`.
- `rust_debug_metal_raw`
  - Debug-only hotspot tracer for metal fallback forensics.
  - When enabled, `MetalRestrictionsPass` prints one warning per encountered raw `ERaw` snippet
    with module plus typed authority/reason attribution
    (`metal raw expr [<module>] [<authority>:<reason>] ...`) to help root-cause remaining fallback
    paths without guessing ownership from the Rust text. Source-backed fragments anchor the warning
    at their exact Haxe origin; compiler-generated fragments fall back to their owning module.
- `rust_metal_allow_fallback`
  - In `metal`, downgrades contract violations (including `ERaw` fallback detection) from errors to warnings.
- `rust_metal_contract_hard_error`
  - Advanced override that forces hard-error metal contract enforcement.
  - Primarily intended for policy/CI wiring where explicit hard-fail is required.
- `rust_portable_native_import_strict`
  - In `portable`, escalates native target-module import diagnostics from warnings to errors.
  - Native-target imports are reported in `contract_report.*` artifacts. `nativeImportHits`
    preserves source-text import diagnostics; `nativeImportHitsTyped` records user-source typed
    usage such as aliases and fully-qualified `rust.*` references.
- `rust_metal_viability_warn`
  - In `metal`, emit one compile-time viability summary warning (score + blocker counts + top modules).
  - Intended for CI/review loops while reducing fallback hotspots ahead of full report artifacts.
- `rust_metal_viability_report`
  - In `metal`, emit deterministic viability artifacts in the generated crate root:
    - `metal_report.json` (machine-readable)
    - `metal_report.md` (human-readable)
  - Uses the same typed snapshot as warnings, so reports and diagnostics stay in sync.
- `rust_contract_report`
  - Emit deterministic contract artifacts in the generated crate root:
    - `contract_report.json` (machine-readable)
    - `contract_report.md` (human-readable)
  - Includes effective contract flags (`contract`, strictness, async/no-hxrt/string mode),
    backend identity (`backendId`), family pin metadata (`familyStdPin.*`), native-import portability markers,
    typed native-import hits (`nativeImportHitsTyped`), admitted surface contracts (`consumedSurfaces`), selected native representation decisions
    (`nativeRepresentationPlan`), and current warning/error diagnostics.
- `rust_runtime_plan_report`
  - Emit deterministic runtime-plan artifacts in the generated crate root:
    - `runtime_plan.json` (machine-readable)
    - `runtime_plan.md` (human-readable)
  - Records runtime identity (`runtimeId`), effective mode (`no_hxrt|default_features|selective`),
    selected feature set, family pin metadata (`familyStdPin.*`), and typed provenance entries
    (`module`, `define`, `dependency_edge`).
  - Schema v4 also records semantic runtime requirements (`runtimeRequirements`) and the aggregate
    fallback state (`fallbackSummary`) so `hxrt` use is tied to source/runtime semantics rather than
    inferred from generated `hxrt::` paths.
- `rust_optimizer_plan_report`
  - Emit deterministic optimizer-plan artifacts in the generated crate root:
    - `optimizer_plan.json` (machine-readable)
    - `optimizer_plan.md` (human-readable)
  - Records executed pass order, applied optimization counts, skipped-reason counts,
    family pin metadata (`familyStdPin.*`), and aggregate convergence metrics
    (`cloneElisions`, `loopOptimizations`).
- `rust_representation_crossing_audit`
  - Internal test/review switch; ordinary projects should not enable it.
  - Emits `representation_crossing_audit.txt` in the generated crate root. Each user-value row shows
    the private relative source range, saved conversion kind, reuse choice, action number, and whether
    Rust lowering consumed that saved action exactly once. Compiler-created Dynamic values are listed
    separately so they cannot hide a missed user conversion.
  - The focused representation contract compares this file across repeated builds. It is a debugging
    record, not a stable application artifact or public report schema.
- `rust_value_struct_inference_report`
  - Internal review switch; ordinary projects should not need it.
  - Emits `value_struct_inference.txt` in the generated crate root. It lists each class that the
    compiler lowered to a plain Rust `Copy` struct without `@:rustStruct` (`accepted|<class>|<file>:<line>`),
    and each class that had that shape but stays a shared class, with the first reason and where it
    was found (`rejected|<class>|<rule>|<file>:<line>|<message>`). See `docs/value-structs.md`.
  - Lines are sorted and paths are repository-relative, so the file is the same across builds. It is a
    review aid, not a stable report schema.
- `rust_no_inferred_value_structs`
  - Turns off value-struct inference: every class without `@:rustStruct` stays a shared class
    (`HxRef<T>`), as before inference existed. Use it to compare output or performance, or to rule out
    inference while you investigate a problem. Explicit `@:rustStruct` classes are not affected.
- `rust_thread_model=shared|single|auto`
  - `shared` (default): every object and array can be shared between threads. It has an atomic counter and a
    lock.
  - `single`: objects have plain counters and no locks, so programs that work with many small objects run
    faster. Rust rejects such an object if it reaches another thread.
  - The compiler refuses `single` for a program that uses `sys.thread`, `rust.concurrent`, `rust.async`,
    `sys.net` or `sys.ssl`, that adds its own Rust files, or that has `@:rustTest` methods. See
    [Threading](threading.md).
  - `auto`: the compiler uses `single` for a program that can have it, and `shared` for every other program. It
    also uses `shared` when the application has its own Rust code: `__rust__`, `@:rustImpl`, `extern` types or
    Cargo dependencies.
  - `single` cannot be combined with `rust_no_hxrt`, which has no runtime to choose a form for.
- `rust_no_hxrt`
  - Metal-only minimal-runtime mode.
  - Omits bundled `hxrt` emission and `Cargo.toml` dependency.
  - Runs source/typed-AST no-hxrt eligibility before lowering for known semantic blockers such as
    `dynamic`, `reflection`, runtime anonymous objects, and platform abstractions.
  - Enforces a no-`hxrt` generated output contract after lowering (compile error on runtime references).
  - Incompatible with:
    - `rust_string_nullable`
    - `rust_async`
    - `rust_hxrt_default_features`, `rust_hxrt_no_feature_infer`, `rust_hxrt_features`

## Cargo command controls

- `rust_cargo_subcommand=build|check|test|clippy|run`
  - Non-zero Cargo exits are propagated as Haxe compilation failures.
- `rust_cargo_cmd=<binary>`
- `rust_cargo_target_dir=<path>`
- `rust_cargo_features=feat1,feat2`
- `rust_cargo_no_default_features`
- `rust_cargo_all_features`
- `rust_cargo_jobs=<n>`
- `rust_cargo_locked`
  - Adds Cargo `--locked`. Generated applications should commit their app-owned `Cargo.lock` and
    enable this in CI/release builds so the reviewed resolver-3 graph cannot drift implicitly.
- `rust_cargo_offline`
- `rust_cargo_quiet`
- `rust_cargo_toml=<path>`
  - Override full generated `Cargo.toml` template. Keep `[profile.dev] overflow-checks = false`
    in it: Haxe `Int` arithmetic wraps, and Rust debug builds otherwise panic on overflow.
- `rust_cargo_deps_file=<path>`
  - Append dependency lines under `[dependencies]` from file.
- `rust_cargo_deps=<toml-lines>`
  - Inline dependency lines fallback.

## Interop and extra sources

- `rust_extra_src=<dir>`
  - Copy `.rs` modules into generated crate `src/` and auto-include them.

## Strictness and boundary enforcement

- `reflaxe_rust_strict`
  - Enforce strict no-injection policy for user project code.
- `reflaxe_rust_strict_examples`
  - Enforce strict policy in repo examples/snapshot paths.
- `rust_send_sync_strict`
  - Escalate `HXRS-SEND-SYNC-WARNING` spawn-boundary diagnostics to
    `HXRS-SEND-SYNC-ERROR` compile errors.
  - Useful in CI to forbid capturing borrow-only (`rust.Ref`, `rust.MutRef`, slices, `rust.Str`)
    or `Dynamic` values in `Thread.create(...)` / `Tasks.spawn(...)` closures.

## Lane metadata

- `@:rustMetal`
  - Canonical portable-lane metadata for strict metal island enforcement.
- `@:haxeMetal`
  - Compatibility alias; existing code remains supported, but new code should use `@:rustMetal`.
- `@:rustAllowRaw`
  - Scoped raw-`__rust__` authority for a tagged module/type.
  - Intended for narrow low-level abstraction islands that still need raw injection while
    `reflaxe_rust_strict` or `reflaxe_rust_strict_examples` is enabled.
  - Does not bypass `metal` or `@:rustMetal` raw-fallback restrictions; those are enforced later by
    metal-clean policy passes.
  - Document the boundary with `Why / What / How` HaxeDoc where the abstraction is declared.

## Notes on defaults

- If no string mode define is provided:
  - portable defaults to `rust_string_nullable`.
  - metal defaults to non-null string mode.
- `target.name` is read internally by compiler macros; users typically do not set it directly.
- The library's `haxe_libraries/reflaxe.rust.hxml` and the packaged `extraParams.hxml` set Reflaxe's
  `reflaxe.disallow_build_cache_check`. Through the Haxe compile server (`haxe --wait` / `--connect`), each
  request then generates Rust for every type instead of only the types Haxe re-typed, which broke this
  target's crate-wide output. Do not remove it. A project that keeps its own copy of
  `reflaxe.rust.hxml` should copy the define too; without it the compiler still turns the partial rebuild
  off, but Reflaxe adds a build macro to every class.
- The same files set Haxe's `eval-call-stack-depth` to 100,000 interpreter frames (Haxe's default is
  1,000). The compiler walks typed expressions recursively, about ten frames per level of nesting, so at
  the default a body with about 300 levels of nesting, such as a long string concatenation, stopped the
  compile with "Uncaught exception Stack overflow". 100,000 frames cover about 10,000 levels on the Haxe
  side; rustc's parser has its own limit for nested `if`/`else`, about 500 levels. Haxe reads the value
  when it creates its macro interpreter, and a compile server keeps that interpreter, for every project
  it serves, until the server restarts (failed requests do not reset it). A server that first compiled a
  project without the define therefore keeps 1,000 frames: restart it, or pass `-D no-macro-cache`. A
  project that keeps its own copy of `reflaxe.rust.hxml` should copy this define too.

## Related docs

- `docs/profiles.md`
- `docs/metal-profile.md`
- `docs/async-await.md`
- `docs/workflow.md`
- `docs/interop.md`
- `docs/v1.md`
