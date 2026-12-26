# AI/Agent Instructions for `reflaxe.rust`

## Issue Tracking

This project uses **bd (beads)** for issue tracking.

- `bd prime` — workflow context
- `bd ready` — unblocked work
- `bd show <id>` — details
- `bd update <id> --claim` — claim
- `bd close <id>` — complete
- `bd export -o .beads/issues.jsonl` — write the git-tracked issue export from the embedded DB
- `bd dolt push` / `bd dolt pull` — sync the embedded Dolt DB once a remote is configured

Gotcha: `bd` DB state and `.beads/issues.jsonl` can drift because the JSONL file is an explicit export of the embedded Dolt database.
Before committing bead status changes, run `bd export -o .beads/issues.jsonl` and ensure `.beads/issues.jsonl` is included in the commit when modified.
- `.beads/interactions.jsonl` is also tracked as the Beads interaction/audit log. `bd export` does not rewrite it,
  but `bd update` / `bd close` can append to it; if it is modified by the Beads work being committed,
  include it with the Beads bookkeeping unless you are intentionally leaving local interaction history out.
- Modern Beads migration gotcha: this repo has been migrated to the embedded Dolt backend (`bd context` should report `Backend: dolt`, `mode: embedded`).
  Do not use legacy direct SQLite-style `bd --db .beads/beads.db ...` commands; they can open an empty legacy database and remove/hide the JSONL export.
  A diagnostic `git worktree add` normally runs this repository's `post-checkout` hook, and worktrees share the same embedded Beads database. Create disposable worktrees with hooks disabled for that command
  (`git -c core.hooksPath=/dev/null worktree add ...`) and do not run `bd` inside them, so an unrelated comparison cannot import or rewrite the main worktree's tracker state.
  If recovery is needed, first copy `.beads/issues.jsonl` to a temp path, then run `bd init --from-jsonl --reinit-local --prefix haxe.rust --skip-agents --skip-hooks --non-interactive`
  and verify `bd status` matches the JSONL counts before mutating issues.
  The modern backend normalizes the configured prefix to `haxe_rust`; when adding children to the historical `haxe.rust-*` roadmap, use explicit IDs with `bd create --force --id ...`.
  Do not combine `bd create --force --id ...` with `--parent`; the modern CLI rejects that pair.
  For explicit historical IDs such as `haxe.rust-oo3.76`, create the issue with the explicit ID,
  let Beads infer the dotted hierarchy, then add only the sibling blocker dependencies you need and
  run `bd export -o .beads/issues.jsonl`.
  Dependency direction gotcha: `bd create --deps blocks:OTHER` means the new issue blocks `OTHER`,
  so the new issue must close before `OTHER`. To model "this issue waits for OTHER", use the
  appropriate depends-on edge instead of `blocks:OTHER`.
- Embedded-Dolt merge gotcha: `.beads/*.jsonl` files are exports for review, not the live database,
  and the pinned Beads 1.1 client has no legacy `bd merge` Git-driver command. Do not add
  `merge=beads` attributes or configure a `bd merge` driver. Before a branch integration, complete
  the normal read-only preflight and verify that the live embedded database contains both issue sets.
  After the integration, run `bd export -o .beads/issues.jsonl` and review the union before staging it.
  If the live database does not contain both sides, stop and use the `$beads` recovery workflow; do
  not silently take either JSONL side.

Milestone plan lives in Beads under epic `haxe.rust-oo3` (see `bd graph haxe.rust-oo3 --compact`).

## Commit Messages

- Keep the conventional-commit subject concise, then add a useful commit body for every non-trivial
  change. Write the body in friendly, beginner-readable language so someone who does not already know
  the compiler internals can understand what problem was solved.
- Explain what changed, why it matters, and how it was verified. Call out important behavior or output
  changes and name any intentionally deferred scope so the commit does not imply broader closure than
  it provides.
- Prefer concrete descriptions of the old and new behavior over a list of filenames or internal type
  names. Technical details are welcome, but introduce them in plain language and make the practical
  outcome clear first.

## Plain-language communication

- In chat, plans, commit messages, Beads notes, reviews, and user-facing documentation, lead with the
  concrete behavior: what used to happen, what happens now, and why a user should care. Prefer familiar
  phrases such as “exact source location,” “where this generated code came from,” or “saved compiler
  decision” over specialist shorthand such as “provenance,” “semantic authority,” or “evidence ledger.”
- When a precise technical term is genuinely useful, define it in ordinary language the first time and
  keep using the concrete explanation alongside it. Do not assume that recognizing a term means the
  reader understands the underlying behavior, tradeoffs, or failure case.
- Keep explanations beginner-friendly without pretending the work is simpler or more certain than it
  is. State important limits, assumptions, and remaining risks directly; check understanding through
  concrete examples rather than confidence-signaling jargon. This avoids the Dunning-Kruger trap of
  mistaking a shallow label for a clear mental model.

## Thinking Levels (Bead Labels)

Use a `thinking:*` label on active beads so execution effort matches task risk.

- `thinking:low`
  - Mechanical edits, simple docs cleanup, straightforward renames, obvious wiring.
- `thinking:medium`
  - CI/job plumbing, runner scripts, artifact flow, bounded retry/timeout logic.
- `thinking:high`
  - Parity contracts, gate semantics, dependency graph changes, perf-policy changes, compiler/runtime architecture decisions.
- `thinking:xhigh`
  - Scope-definition changes, release enforcement, implementation choices that affect exact source
    locations, or any task where a wrong decision would create misleading 1.0 evidence.

Agent policy:

- When a bead has a `thinking:*` label, match reasoning depth to that label automatically.
- If a claimed bead has no `thinking:*` label, infer one immediately and add it before substantial work.
- Use `show-me-your-work` for long-running, unattended, or multi-phase work that a human will review
  after the fact. Keep its decision log and run the skill's required fresh-context subagent review
  before handoff. Using this skill is explicit authorization for that review subagent; it does not
  authorize unrelated delegated implementation. This review checks whether the recorded decisions,
  evidence, and verification tell the truth. It is separate from Oracle review.
- `thinking:xhigh` should get a second-pass review before closure.
  - Use Oracle only when the work is also genuinely critical and remains unusually hard, materially undefined, non-convergent, or in need of a higher-quality independent challenge.
    - Invoke the globally installed `$oracle-review` skill for planning or review and let its caf-oracle facade own the ledger, agent provenance, checked evidence, browser dispatch, recovery, response capture, disposition, and archive. Do not maintain a parallel `/tmp/oracle` queue or manually upload and paste when the tool is available. If `$show-me-your-work` is active, link its concise trail to the request rather than duplicating artifacts.
    - Oracle bundle completeness gotcha: do not assume a Repomix/archive command included tracked,
      vendored, hidden, lock, license, generated-consumer, or release-artifact files merely because
      they were requested in the prompt. Before handoff, inspect the archive inventory and record
      the reviewed commit plus artifact names/sizes/digests. Treat a reviewer report that a requested
      file was absent as an evidence-bundle omission until the repository and hosted artifact are
      checked independently; do not create a fake product defect from an upload omission.
  - Otherwise use an explicit written second-pass design review recorded in the bead comments.
- Oracle is a review/escalation tool for `thinking:xhigh`; it is not a substitute for implementation, tests, or CI evidence.
- Request Oracle review before closing a `thinking:xhigh` bead when the change defines or enforces a
  high-consequence contract: release approval, compatibility or public-surface claims, compiler-wide
  representation rules, exact source-location guarantees, security boundaries, migrations, or proof
  used to justify a 1.0-quality claim. Request another Oracle pass after addressing `CHANGES REQUESTED`
  when the bead still depends on Oracle approval; send a bundle for the exact new commit rather than
  reusing the earlier archive.
- Oracle is normally unnecessary for `thinking:low`, `thinking:medium`, or `thinking:high` work when
  focused tests and ordinary review can settle the question. Escalate if the work grows into an
  `xhigh` decision, evidence conflicts, or a plausible mistake could look correct while approving a
  release or broad product claim. Do not request Oracle merely because a change is large, slow, or
  technically unfamiliar.

## Product Source of Truth

- Requirements + architecture: `prd.md`
- Target: **Haxe 4.3.7 → Rust** via Reflaxe

## Top Priority Goals

The owner set these as the top priorities on 2026-12-02 and 2026-12-03. They come before new features. Judge them by measurements, not by inspection alone.

1. **Fast compilation.** Compiling Haxe to Rust should feel almost instant. The Haxe step must never dominate the edit-build loop. Treat a compile-time regression as a bug.
2. **Metal runs like Rust.** Metal is Rust with a Haxe surface. A metal program should match idiomatic handwritten Rust in speed, memory use, and shape. A runtime fallback in metal code (`HxRef`, locks, `Dynamic`, avoidable clones) is a defect: report it and remove it.
3. **Portable runs as fast as the compiler can make it.** Portable keeps Haxe semantics, and the compiler optimizes automatically. When it can prove that a value is never shared, aliased, null, or reflected, it lowers that value the way metal would (plain structs, `Vec`, owned values, direct calls). The aim is for portable code to lower to metal code, so that portable Haxe produces Rust that an experienced Rust programmer could have written by hand.
4. **Production ready, with two first-class paths.** `reflaxe.rust` must be reliable enough to ship: Haxe semantics are kept, the compiler does not crash on valid Haxe, a rejected program gets a clear diagnostic at its Haxe line, and the limits are documented. It serves two ways of working:
   - **Safe Rust from Haxe.** Ordinary portable Haxe compiles to safe Rust automatically: no `unsafe` in generated code, and the program is sound by construction.
   - **Rust written in Haxe.** Metal gives Haxe developers Rust itself through Haxe syntax and types: ownership and borrowing, traits, value types, and Rust APIs, so a team can write Rust via Haxe.

A change that makes compilation or generated programs slower needs a measured reason. When choosing between equal fixes, pick the one whose generated Rust is closer to handwritten Rust.

## Strategic Goal

- Primary long-term goal: make `reflaxe.rust` the best way to write production Rust outside of writing raw Rust directly, by combining Haxe ergonomics with Rust-level performance, safety, and readability, while preserving an explicit portable path through Haxe when users want cross-target portability.
- Use Bun-class systems software as a production-quality north star: the compiler should be capable
  in principle of supporting serious performance-sensitive, cross-platform systems applications of
  comparable complexity without routine handwritten-Rust escape hatches or app-specific compiler
  behavior. This is a capability criterion, not a commitment to build or rewrite Bun. A future
  `BunHx` may be used as a bounded validation project, but any gap it exposes must be fixed as a
  generic compiler/runtime/typed-facade contract with reusable evidence.

## Typeful Haxe and Rust Output Quality

- Treat well-typed Haxe as the source language contract. Compiler, runtime, std overrides, tests, and examples should use concrete types, `typedef` schemas, abstracts/newtypes, enum abstracts, typed enums, and GADT-style typed enum patterns where Haxe can express them. Avoid strings as domain models when a stronger representation is practical.
- Keep stringly typed values at real boundaries only: JSON/protocol IO, CLI/env/filesystem inputs, metadata names, target syntax tokens, or upstream API compatibility points. Convert those values into typed structures immediately after the boundary and keep downstream code typed.
- Use macros when they improve correctness or maintainability: deriving repetitive validators/bridges, centralizing typed target metadata, enforcing profile/runtime contracts, or preventing schema drift. Avoid clever macro machinery whose generated shape is hard to inspect, hard to test, or harder for haxe.rust to lower cleanly.
- Adapt Rust/Codex-style architecture into Haxe idioms rather than mechanically mirroring Rust. Prefer Haxe abstractions that make invalid states unrepresentable while still giving the backend enough typed information to emit native Rust.
- For any Haxe-to-target compiler or framework layer, target compatibility is the floor, not the Haxe API design ceiling. Target-shaped Haxe APIs are fine when they are intentional and documented for migration, native interop, predictable lowering, performance, ownership, borrowing, or escape-hatch use. Keep 1:1 Rust-shaped facades available where they help users reason about the emitted target, but default canonical APIs to Haxe's strengths: strong types, abstracts, macros, generated references, properties, completion, and compile-time diagnostics. Prefer semantic Haxe wrappers when they improve readability or safety without changing Rust behavior or hiding target costs.
- Generated Rust quality is a first-class product requirement in every profile. Output should be readable, idiomatic, warning-clean, rustfmt-friendly, and close to hand-written Rust performance and runtime footprint wherever Haxe semantics permit. `hxrt` should remain lightweight and used only where semantics require runtime support.
- Stdlib lowering should prefer direct, idiomatic, efficient Rust or the thinnest typed runtime primitive that preserves the Haxe std contract. Do not route std APIs through broad runtime layers, dynamic handles, or allocation-heavy adapters just because it is easier to bind; use `hxrt` only when it is required for semantics, ownership/non-clone handles, platform abstraction, or shared safety checks. When `hxrt` is required, keep the helper narrow, typed, low-overhead, and shaped like hand-written Rust. If a stdlib API currently needs a heavier runtime path, track or fix that as a generic compiler/runtime improvement rather than normalizing the overhead.
- Runtime-helper austerity rule (strict): adding or expanding `hxrt` is a last resort, not a convenience path. Before touching `runtime/hxrt/**` or `std/hxrt/**`, add or review a fixture that states the desired emitted-Rust contract and attempt compiler-only lowering whenever the needed information is available from the typed AST, metadata, literals, or existing target primitives. Do **not** add runtime helpers for facts the compiler already knows or can cheaply encode, including optional/required field status, literal defaults, typed structural field reads, static access paths, nullable wrapping at typed callsites, borrow-region syntax, name/path normalization, or generic dispatch shape. An `hxrt` change is allowed only for semantics that genuinely exist at runtime, such as identity/aliasing storage, `Dynamic`/reflection payloads, exceptions/unwind payloads, platform/sys abstractions, cross-thread safety, shared ownership/interior mutability, or non-clone/native handles. If an `hxrt` helper is still required, document why generated code is insufficient in code comments plus Beads evidence, inspect the emitted Rust shape, and add focused coverage for both the runtime helper and generated callsite.
- Native facade helper policy (strict): `std/rust/native/*.rs` modules are typed Rust helper islands shipped with generated crates and must not become a shadow runtime. Prefer compiler lowering when the operation is a pure, closed transformation from typed AST, metadata, literals, or existing Rust primitives. A native helper is allowed only for a narrow typed `rust.*` / metal facade or documented std bridge that owns or safely wraps a real Rust type/resource the current Haxe/compiler surface cannot express cleanly without raw snippets, dynamic handles, layout assumptions, or noisy generated Rust. Valid reasons include private-field/native-layout wrappers, RAII/resource lifecycle, partial moves, pipe/stream/socket ownership, lifetimes/HRTB, const generics, trait impl bodies, macro-heavy setup, contained `unsafe`, narrow typed validation at a native boundary, or an explicit `hxrt-bridge` contract for existing Haxe runtime representations. Forbidden helper growth includes undeclared `hxrt` dependencies, `Dynamic`/`Any`, type-erased registries, broad handles, reflection-like dispatch, portable `sys.*` semantics under `rust.*`, generic platform abstraction, allocation-heavy adapters where direct Rust values are available, or catch-all helper modules that collect unrelated behavior. Every new or expanded helper must update `docs/native-facade-manifest.json` with its owning Haxe facade, why compiler lowering is insufficient today, classification (`permanent-native-facade`, `lowering-candidate`, or `experimental-scaffold`), runtime contract (`no-hxrt` or `hxrt-bridge`), allowed dependencies/imports, forbidden growth, evidence owner, and code-line review budget; then run `npm run guard:native-facade-manifest`.
- Generated Rust quality must be actively inspected for new compiler/runtime boundaries, not merely inferred from successful compilation. When a change introduces a new abstraction, lowering path, native facade, or runtime helper, review the emitted Rust shape and keep it warning-clean, rustfmt-friendly, and close to hand-written Rust in ownership, allocation, trait/object use, and module layout. Avoid adding Haxe-facing artifacts, compatibility wrappers, or runtime helpers unless they carry a real typed contract, remove meaningful duplication, or preserve required Haxe semantics; delete scaffolding once its temporary purpose is gone.
- Expose low-level Rust authority through typed Haxe surfaces and generic backend primitives. Native handles, RAII guards, ownership/borrow-shaped references, process/socket/terminal/SQLite primitives, and zero/low-copy data flow should be available through documented externs, metal/native facades, `rust.*` primitives, or compiler-supported abstractions rather than through app-side `Dynamic`, stringly escape hatches, raw generated-Rust edits, or project-specific `__rust__` snippets. If a consumer needs a Rust primitive that haxe.rust cannot express cleanly yet, treat it as a generic compiler/runtime feature gap with tests and docs.
- Systems facade policy: keep portable `sys.*` semantics separate from Rust-native metal facades.
  Do not remove `hxrt` from `sys.io.File`, `sys.io.Process`, sockets, TLS, or DB wrappers merely
  because the underlying Rust primitive is available; those APIs may need runtime handles for Haxe
  compatibility. When direct Rust ownership/no-hxrt behavior is the desired contract, add or extend a
  typed `rust.*` / metal facade with fixtures and output-shape evidence instead of weakening portable
  semantics.
- If typeful, idiomatic Haxe produces poor, noisy, clone-heavy, stringly, or runtime-heavy Rust, treat that as a generic compiler/runtime gap. Fix the lowering, planner, runtime API, or printer with generic tests instead of teaching consumers to contort source code around compiler artifacts.

## Core Guardrails (compiler)

- After Haxe applies `@:native`, an extern and a concrete class or enum can have the same module,
  package and name. Keep their emission decisions separate. Exercise both traversal orders in
  `test/scripts/multi-classpath-emission.test.js` when changing these keys.

- Keep the pipeline **AST-first**: Builder → Transformer passes → Printer (avoid string-gen except at the printer).
- Prefer typed analysis + passes over regex/string heuristics.
- Framework-first rule: before adding local helpers for concepts a framework already models (module identity, source ownership, build layout, type usage,
  output registration, metadata extraction), check and use the framework/Haxe typed APIs first. Only add a local adapter for the missing boundary,
  keep it narrow, and document why the framework primitive is insufficient there.
- Compile-time-first lowering rule: when typed Haxe information gives a closed answer, encode that answer in Rust AST/lowering instead of making generated code ask `hxrt` at runtime. If an implementation idea starts with a new runtime function, first write down which source/typed information is unavailable to the compiler; without that proof, fix lowering, planner, analysis, or printing instead.
- Lowering ownership order (strict): choose the narrowest layer that can express the contract, in
  this order: (1) typed compiler analysis/lowering that emits direct idiomatic Rust, (2) a narrow
  typed native facade only when Rust lifetimes, ownership, traits, resources, macros, layout, or
  contained `unsafe` cannot be represented cleanly by the current Haxe/compiler surface, and
  (3) `hxrt` only for semantics that genuinely require runtime state or coordination. Do not skip
  directly to a native helper or `hxrt` because it is easier to implement. A runtime solution is a
  rejected design when the compiler already knows the concrete type, field shape, default, subtype
  relation, ownership conversion, module path, or other fact needed to emit the Rust operation.
- Architecture policy: when warnings/regressions come from emitted Rust shape (lowering/printer artifacts),
  fix the compiler pass/lowering logic instead of relying on style-level source workarounds (for example rewriting app code to avoid explicit `return` in lambdas).
- Anonymous runtime-record shape gotcha: validate every declared field of a `TAnonymous` value before
  constructing the runtime record or converting that typed value to `Dynamic`, including `@:optional`
  fields omitted from an object literal and concrete branch results hidden by a contextual Dynamic
  `if`/`switch`. A direct write should still point to the exact stored value. When no value exists yet,
  point to the anonymous value whose complete declared shape is unsupported. Do not rely only on
  `Reflect.setField` call-site checks: a runtime field name or an already-Dynamic receiver has lost the
  typed field declaration needed to prevent owned-value versus borrowed-read mismatches.
- Workaround policy (strict): do not land temporary workarounds. Fix the root cause in compiler/runtime lowering and add or update regression coverage in the same change.
- Single-source convergence policy (strict): when a defect is caused by the same contract, version,
  schema, status, or policy fact being maintained independently across code, config, docs, generated
  artifacts, and workflows, fix the ownership model instead of adding a checker that preserves the
  duplication. Establish one structured authoritative source, generate every mechanically derivable
  consumer from it, and make local/CI validation compare regenerated outputs byte-for-byte. Workflows
  that publish or package those consumers must invoke the same generator and verify the resulting
  artifact from the same source. A standalone cross-file/phrase-scanning guard is allowed only when a
  consumer genuinely cannot be generated; document that constraint, the replacement/deprecation
  condition, and the Beads evidence beside the guard. Do not normalize a synchronization bandage into
  permanent architecture merely because it catches the current symptom.
- Portable mode first; keep a single runtime abstraction point so backends can evolve (e.g., `HxRef<T>`).
- `HxRef<T>` lifecycle gotcha: protect Haxe-visible nullability, shared identity, alias-visible mutation,
  and deterministic cleanup of acyclic payloads, but never treat the current `Arc`/`HxCell`/lock
  representation as API. Strong `HxRef` cycles are intentionally retained without a tracing GC;
  prove that boundary with deterministic `Drop` counters plus weak observers, document explicit
  cycle breaking, and do not add a collector without demonstrated workload evidence. Apply
  `Clone`/`Send`/`Sync`/`'static` bounds only where generated semantics or a real thread/dynamic
  crossing requires them; diagnose unsupported crossing at the Haxe source boundary rather than
  globally banning typed single-thread native values.
- Native lock callback gotcha: `rust.concurrent.Mutexes` / `RwLocks` callback helpers intentionally
  hold the real Rust guard for the callback's complete duration. Never unlock around the callback to
  avoid a deadlock; that silently removes atomicity. Because the compiler cannot know a callback's
  dynamic handle identity, HXRT must reject every same-handle operation before lock acquisition with
  the catchable `HXRT-LOCK-REENTRANCY` String prefix, using an unwind-safe scoped marker. Different
  handles may nest, but applications own one consistent cross-thread lock order. Keep the subprocess
  matrix in `npm run test:native-lock-reentrancy` exhaustive over public lock operations.
- Prefer `import` (and small local `typedef` aliases when appropriate) to avoid verbose fully-qualified type paths in compiler code
  (example: avoid `reflaxe.rust.ast.RustAST.RustMatchArm` when `import reflaxe.rust.ast.RustAST.RustMatchArm` lets you use `RustMatchArm`).
- Prefer strong typing: avoid `Dynamic` in compiler/runtime/examples unless the upstream Haxe API forces it (for example `haxe.Json.parse`, cross-thread message payloads, exception catch-alls).
  When you must cross a `Dynamic` boundary, immediately validate/cast/convert into a typed structure (often a `typedef` schema) and keep the rest of the code typed.
- `Dynamic` policy (strict): use `Dynamic` only when explicitly justified by upstream std/API contracts or unavoidable runtime boundaries.
  Default to concrete `typedef`/class/abstract/external bindings and leverage Haxe’s type system end-to-end.
- `Reflect`/`Any` policy (strict): avoid `Reflect.*` APIs and `Any`-typed payloads in first-party compiler/runtime/example code.
  Prefer typed fields/enums/interfaces; if an upstream/runtime boundary forces `Reflect` or `Any`, keep it tightly scoped and convert back to typed data immediately.
- Compatibility policy (stable releases): avoid silent breakage.
  For intentional breaking changes, require explicit migration notes in docs and linked Beads issues.
- For unavoidable stdlib API boundaries, prefer a descriptive `typedef` alias module (for example `*Types.hx` under `std/rust/_std`)
  so raw `Dynamic` is centralized and documented instead of scattered across implementation files.
- Path privacy policy: never disclose machine-specific absolute local paths (for example `<home>/...`).
  Always use repository-relative paths; for sibling repos, use relative references like `../haxe.elixir.reference`.

## Meta (keep instructions current)

- When a new “gotcha”, policy decision, or workflow trick is discovered, write it down in the **closest scoped `AGENTS.md`** (add one if needed), not just in chat.
- Documentation sync policy: when behavior, profile contracts, public workflow, user-facing status,
  or evidence changes, update the closest relevant docs in the same pass. Check whether `README.md`
  and `docs/faq.md` need a public-facing note; if they do not, record why in the final response or
  Beads evidence rather than silently letting entrypoint docs drift.
- Architecture-claim aggregation gotcha: `docs/architecture-capability-manifest.json` is the source
  for the generated claim review and README/FAQ summary blocks; run
  `npm run docs:sync:architecture-capability` instead of hand-editing those consumers. An old
  impossibility objection may have a closed narrow counterexample while the unqualified broad
  product claim remains open. Do not collapse that mixed state to the worst linked status and call
  the objection simply open; render both facts (for example, “refuted as a necessity; broad closure
  open”). A closed status proves only the exact claim wording, not every neighboring capability.
- Fix/test policy: after each fix, update tests and/or add a regression test (snapshots, runtime tests, or example test harness), unless an existing test update already covers the behavior change.
- Output-identity check for refactors that must not change output: `npm run dev:output-tree-diff -- [--base <ref>] [<fixture dir>[:<hxml>] ...]` compiles fixtures with the working tree and with a base commit (default: merge base with origin/main), every report define on, and compares every output file (including `rust-source-map.json`, `_GeneratedFiles.json` and the report files, which the snapshot suite does not compare) and the compiler's messages. Use its output as evidence in such a PR.
- Contract-first TDD policy (strict): for non-trivial compiler/runtime/std behavior changes, start by adding/updating the expected test contract first (snapshot, negative fixture, policy/harness assertion), confirm failure, then implement and re-run targeted checks plus full harness.
  For deterministic report/artifact features, include repeatability assertions (run twice, compare outputs byte-for-byte) in CI guards.
- Public-compatibility graph gotcha: `docs/public-compatibility-manifest.json` schema v2 contains generated type/operation signatures and transitive shipped-type closure for the installed Haxelib class path. Do not hand-edit generated surface fields. After an intentional public Haxe declaration change, run `npm run docs:compatibility:refresh`, review the manifest and generated review-summary diff, and explicitly classify any new non-internal type or operation. The lexical graph is structural evidence only; it never substitutes for typed, semantic, failure-path, or lifecycle evidence required for stable admission.
- Internal-helper boundary rule: application source must not import or fully qualify `haxe.BoundaryTypes.*`, `hxrt.*`, `reflaxe.rust.*`, or `rust._internal.*`; use the public Haxe/std or `rust.*` facade. Keep the canonical roots and exact public exceptions in `reflaxe.rust.analyze.InternalHelperBoundary`, then refresh the compatibility graph. Public facades may resolve transitively to internal handle types, so enforcement must inspect user-authored source spelling rather than followed typedef/type-usage paths. `reflaxe.rust.macros.RustInjection` is the sole current exact exception and remains `raw-experimental`; do not widen the compiler namespace to add another exception casually.
- Independent-consumer QA cadence: after any important complex task or milestone that changes compiler lowering, runtime behavior, std overrides, profile policy, report schemas, generated Rust shape, or metal/portable semantics, run `npm run test:codex-hxrust` when the sibling `codex-hxrust` checkout is available. Treat it as the local app-level pressure test for this compiler, not as a replacement for focused fixtures. If it is skipped, state the reason in the final response or Beads evidence. For small docs-only/mechanical edits, this QA is optional.
- Consumer-app QA boundary: `codex-hxrust` is an independent application that happens to compile
  through this backend, not a compiler-owned test fixture. Do not add haxe.rust-specific scenarios,
  markers, assertions, or workflow wiring to that repository merely to deepen compiler evidence.
  Purpose-built portable/metal runtime contracts belong under this repository's tests or examples.
  The consumer check should invoke the app's normal documented build/test command unchanged; when
  it exposes a generic backend defect, minimize and permanently regress that defect in haxe.rust.
- Escalation visibility rule: when a task crosses the threshold for extended thinking or Oracle review, say so explicitly in chat before escalating.
  Do not silently switch into a deeper-thinking or Oracle-needed path; call out why the escalation is warranted and what question it is meant to resolve.

## Documentation (HaxeDoc)

- For any **vital** or **complex** type/function (compiler, runtime, `std/` interop surface), write **didactic HaxeDoc** using a clear **Why / What / How** structure.
- Documentation threshold rule: do not reserve HaxeDoc only for obviously "big" constructs or artifacts.
  If a type/function/abstract/macro/extern override/metadata pattern is even slightly non-obvious, surprising, or easy to misuse, document it with **Why / What / How** HaxeDoc where it is declared.
  For non-code artifacts that need explanation (generated report schemas, fixture formats, CI-facing outputs), document them at the closest emission point or owning docs page with the same **Why / What / How** standard.
- Be intentionally verbose when it prevents misuse (ownership/borrowing, injection rules, Cargo metadata, `@:coreType`/extern semantics, etc.).
- If you use a **non-trivial Haxe feature** (extern overrides, abstracts, `@:from/@:to`, macros, metadata-driven behavior, `@:native`, `@:coreType`, `@:enum abstract`, typed-ast patterns, etc.), add **comprehensive** HaxeDoc explaining why it exists and how it affects codegen/runtime semantics.
- This repo is a **reference compiler** for backend authors: every non-obvious compiler/runtime/std design decision should be documented where it lives, with explicit tradeoffs and rationale that other Haxe compiler implementers can follow.
- Boundary rule: whenever code crosses an unavoidable dynamic/native boundary (`Dynamic`, `extern`, `untyped __rust__`, runtime FFI), add HaxeDoc that states **why the boundary is required**, what typed shape is expected on each side, and how callers should return to typed code immediately after crossing it.
- Treat docs as part of the stability contract: if behavior changes, update the relevant HaxeDoc and (when applicable) `docs/*.md` + snapshots.

## Prior Art (local reference repos)

- Use `../haxe.elixir.reference` for patterns/APIs we previously used for the Haxe→Elixir target.
- Use `../haxe.elixir.codex` for the original Haxe→Elixir compiler implementation (**read-only; do not modify anything in that repo**).

## Important Lessons (POC)

- Representation cache keys must keep subjects and source paths separate. Both accept `|`, so
  joining the fields can return another value's type and location. Classify first to preserve
  saved reads. Check explicit nullability even for references that are always nullable, and
  compare the complete origin with `RustDecisionOrigin.sameLocation`. Keep both lookup orders
  in `RustRepresentationTypeContractMacro`.

- CI timing-wrapper gotcha: a shell function that runs a command and then prints elapsed time will
  otherwise return the print command's success status. Always capture and explicitly return the
  wrapped command's exact status, including when the wrapper is called from `if` / `if !` contexts
  where `set -e` is suppressed. Reuse `scripts/ci/timed-command.sh` and keep
  `npm run test:timed-command-failure-propagation` wired into hooks.
- Generated-artifact cleanup gotcha: `npm run test:clean-artifacts` validates the cleanup script
  against a temporary fixture. It does not clean the working tree.
  Use `bash scripts/ci/clean-artifacts.sh --outputs` to remove generated test and example outputs.
  Use `--all` if the owned build caches must also be removed.
  Run the npm contract test separately.
  Clean artifacts periodically after completed build-heavy work and before handoff.
  Before you remove a disposable clone or worktree, verify its exact path.
  Make sure that the clone or worktree contains no unique work.
  Keep the active integration checkout until its commits are durable elsewhere.
- Pre-commit trigger gotcha: under `set -o pipefail`, `printf ... | grep -q` can report failure after a
  real match when `grep -q` exits early and the producer receives `SIGPIPE`. Match the captured staged
  file list with a here-string (`grep -Eq PATTERN <<<"$STAGED_FILES"`) so evidence gates cannot be
  skipped nondeterministically.
- Installed-hook freshness gotcha: `npm run hooks:install` copies `scripts/hooks/pre-commit` into
  `.git/hooks/pre-commit`, then lets modern Beads append its explicitly marked integration section.
  Editing the tracked source does not update the active hook automatically. Keep the hook's
  fail-closed bounded-prefix comparison and reinstall before committing a hook change.
- Beads hook ownership gotcha: the tracked repository hook must never call `bd hooks run pre-commit`.
  That command belongs only to the Beads-managed outer section, which already invokes any chained
  hook content; calling it from repository validation creates an infinite `pre-commit` /
  `pre-commit.old` cycle. Use explicit managed markers, remove only positively identified legacy
  repository chains, keep `npm run test:git-hook-installation` wired into hooks/CI, and generate the
  template installer from the root source with `npm run hooks:sync-template`.
- Cargo MSRV-resolution gotcha: generated crates remain edition 2021 but must select resolver 3 from
  `rust-toolchain-policy.json`. Its MSRV-aware fallback is only a preference for dependencies that
  publish `rust-version`; it does not replace exact-minimum compilation. Application `Cargo.lock`
  files are app-owned, preserved, committed after review, and consumed with `--locked` in CI/release
  builds. Mandatory compiler checks use the reviewed locks and normalized metadata under
  `test/compatibility-baselines/fresh-cargo-resolution`; crates.io publishing must never veto an
  unchanged commit. The read-only weekly observer resolves twice from empty Cargo homes and reports
  drift. To update the reviewed graph, record the observer's closed candidate-tree SHA-256 while
  inspecting that exact candidate, then pass the digest to the separate admission command with the
  paired Cargo/rustc binaries from exact Rust 1.96. Do not recompute the review digest at admission.
- Release-input ownership gotcha: release notices, SBOM entries, vendored Reflaxe records, and the
  packaged Haxe source record must be read from code-owned exact paths, not editable pointers in an
  evidence file. Every consumed package input must be a regular Git blob; reject symlinks, gitlinks,
  path traversal, and files outside the reviewed package roots before generation. The final verifier
  must compare the packaged license/source records with the facts printed in the packaged notice and
  SBOM, so two tools cannot agree on a different local file and call it reviewed.
- Release-scale/parser gotcha: repository-wide `git ls-files` output can exceed Node's 1 MiB
  synchronous-process default even on the current tree, so stream it or set and test an explicit
  repository-sized output limit. Match package roots as both the exact name and descendants so a
  gitlink at `runtime` cannot hide behind a `runtime/`-only prefix. Let Git decode patch path quoting
  through a NUL-delimited command; never infer the complete changed-file set from `diff --git` text
  with a regular expression. Select the SBOM's primary product by its code-owned component ID, not
  editable array order.
- Rustup temp-workspace gotcha: rustup selects a toolchain from each command's working directory.
  A probe can report the repository-pinned `rustc` and then silently execute Cargo or rustc from the
  rolling default toolchain after moving to a temporary fixture outside the repository. Before
  leaving the repository, resolve the concrete Cargo and rustc binaries from the selected rustc
  sysroot and pass both through every temporary build; keep explicit `CARGO_BIN` / `RUSTC_BIN`
  overrides authoritative.
- Reflaxe’s `Context.getMainExpr()` is only reliable when the consumer uses `-main <Class>` (don’t rely on a bare trailing `Main` line in `.hxml`).
- Windows Python tool-launch gotcha: Lix installs Haxe as an extensionless Node shim. Git Bash can
  execute it, but native Python `subprocess` cannot reliably resolve it as a Windows executable.
  Python CI/E2E harnesses must use `scripts/ci/python_tool_commands.py` so the project-pinned
  `node_modules/lix/bin/haxeshim.js` is launched explicitly through Node.
- Use `BaseCompiler.setExtraFile()` for non-`.rs` outputs like `Cargo.toml` (the default OutputManager always appends `fileOutputExtension` for normal outputs).
- Haxe “multi-type modules” behave like `haxe.macro.Expr.*`: types in `RustAST.hx` are addressed as `RustAST.RustExpr`, `RustAST.RustFile`, etc.
- Haxe enum-constructor namespace gotcha: importing a type from a multi-type module can also make that
  module's enum constructors participate in unqualified name resolution and shadow an imported type
  with the same name. Prefix internal cross-cutting enum constructors (for example `Raw*` and
  `Origin*`) and alias an external type when needed; do not rely on enum-type qualification alone to
  prevent the collision.
- Structural Rust-path gotcha: never add a whole-path string parser/factory to `RustPath`. Build
  validated segments and typed type/const/lifetime arguments at the lowering boundary; the printer
  alone owns `::`, `<...>`, and expression/pattern turbofish punctuation. The same structural path
  intentionally prints `Vec<T>` in type position and `Vec::<T>` in expression position.
- Structural Rust-path analysis gotcha: ownership, mutation, cleanup, clone, metal, and no-hxrt
  passes must use `RustPathAnalysis` for local identity, exact target matching, namespace ownership,
  and recursive traversal. Policy-relevant paths can live inside qualified self/trait roots, nested
  type arguments, const paths, function-trait inputs/outputs, trait bounds, declaration defaults,
  and compound patterns including every `PAlias` wrapper; never inspect printer text or maintain a
  pass-local segment matcher. String scanning is reserved for explicitly classified raw fragments
  whose syntax is unavailable structurally.
- Structural member/closure gotcha: receiver members carry `RustMember`, including typed turbofish
  arguments, and closure parameters carry `RustClosureParameter` with structural patterns/types.
  Never embed `::<...>`, typed bindings, or tuple destructuring in member/parameter strings. Every
  analysis that both counts and rewrites local uses must apply the same lexical shadow boundary:
  match-arm/closure-parameter patterns plus nested `let`/`for` bindings can reuse an outer local's
  spelling, so outer evidence must be rejected after the nested binder enters scope while a `let`
  initializer or `for` iterable still sees the outer binding. Haxe's ignored closure argument `_`
  lowers to structural `PWildcard`, not an identifier. The printer must parenthesize closure-top-level
  or-patterns and or-patterns nested below aliases; raw `|`/`@` precedence never belongs in callers.
  A binder occurrence is not a liveness use, but it is still a hard barrier for pending-declaration
  collapse: retire a pending outer declaration before a same-block shadow, and never attach a nested
  shadow's assignment to that outer declaration.
- Structural Rust-item gotcha: outer attributes must be owned by an `RAttributed` target; never emit
  them as free-standing items that a transform or separator can detach. Inline `RModule` bodies are
  recursive item roots, so every item-aware transform/policy must recurse through modules and
  attributed targets, and files/modules must share one item-separator authority. Keep `mod x;`
  distinct from `mod x { }`, validate attribute/use paths before printing, and use `ELitUnit` for the
  Rust value `()` instead of disguising it as an empty block expression.
- Typed-IR/raw-authority gotcha: `rust-raw-authority-policy.json` is the single source for every
  intentionally opaque Rust boundary. Run `npm run docs:sync:rust-raw-authority` after changing it
  and review the generated call-site inventory; never restore a compiler-owned raw factory. Use
  `RItemGroup` only when an already characterized declaration family requires single-newline
  adjacency, and make every item transform/policy recurse through the group just like an inline
  module. Typed defaults and recovery macros must retain `RustExpr` structure plus an origin reason,
  not round-trip through the printer into `ERaw`.
- Representation-plan gotcha: `rust-representation-policy.json` owns the closed serialized
  vocabulary for Rust storage shapes, ownership/reuse policy, semantic runtime reasons, contextual
  bounds, null encoding, and source value facts. Run `npm run docs:sync:rust-representation-policy` after changing
  it; never hand-edit the generated Haxe enum blocks, component schema, vocabulary table, or the
  version-scoped runtime-reason consumers in the immutable runtime-plan schema/consumer manifest.
  Lowering, clone/reuse logic, runtime/no-hxrt analysis, and thread/task/Dynamic bound inference must
  consume the same validated decision rather than reconstructing a pass-local type classifier.
  Typed-AST collection must classify value-bearing positions rather than every node type: control
  wrappers, type expressions, direct method callees, and declaration method carriers may be typed as
  `Dynamic`, anonymous structures, or functions even though they do not materialize such a value.
  Preserve function-valued fields and real expression results, but suppress those scaffolding shapes
  so runtime/no-hxrt reports do not invent requirements from compiler-internal typing artifacts.
  Capture the complete typed module graph at Haxe's `onAfterTyping` boundary before Reflaxe extracts
  method bodies into per-class compilation data; a late `Context.getAllModuleTypes()` rescan can keep
  declarations while silently losing expression-only runtime requirements and operation checks such
  as `throw`, reflection, or platform calls. Haxe may invoke the callback incrementally, so accumulate
  the latest module reference by `ModuleTypeHelper.getUniqueId()` and consume one deterministic
  snapshot at compile start. Do not key this map with `ModuleType.getPath()`: its suffix test can make
  a primary `NotWidget` and secondary `Widget` declaration collide. Direct call/constructor arguments
  are real value positions even when their syntax is `if` or `switch`; classify the resulting argument
  type without broadly treating control/body wrappers as stored values. Immediately invoked `FEnum`
  constructor targets are call scaffolding, but a constructor assigned to a variable remains a real
  function value.
  A representation-changing crossing needs both the actual expression type and the expected
  destination type before Rust AST construction. Record call/constructor arguments, local
  initializers, assignments, returns, casts, and control-expression results through that shared path;
  a scalar passed to a framework-owned `Dynamic` parameter must not disappear merely because the
  framework method body is outside the user snapshot. Suppress module fallbacks only for the runtime
  reason categories covered by real decisions, never merely because a non-null decision array exists.
  Haxe `Position.min/max` values are source-string coordinates, not the UTF-8 byte ranges promised by
  runtime plans and source maps. Convert through `RustSourcePosition` before serialization and convert
  back before `Context.makePosition`; an ASCII-only span fixture cannot prove this contract.
  Reset `RustSourcePosition` once before the first after-typing capture for a compilation request, then
  retain its private stable-path and display-location maps through final diagnostics. Clearing those
  maps again during a later representation scan loses exact external-classpath locations for wrapper
  expressions such as `throw` and `try`, even though their saved byte ranges are still correct.
  Early exact no-hxrt findings and later broad module-path findings are two incomplete sources of
  information. Combine them unconditionally before diagnostics—an already blocked result does not
  mean collection is complete—and keep exact same-reason expression locations distinct.
  Once a real value position is admitted, recurse through representation-bearing type arguments,
  function signatures, anonymous fields, and typedef targets: an outer native container does not
  make an inner `Dynamic`/HxRef/runtime-backed payload no-hxrt eligible.
  Also scan emitted declaration storage such as enum-constructor payloads even when no expression
  constructs them; the constructor's function-shaped type is a carrier, not a function value.
  Boundary-only `Clone`, `Send`, `Sync`, and static requirements belong at the proven crossing, not
  on unrelated single-thread native values.
  Treat the current representation/lowering plan as the intentionally small intermediate layer
  between typed Haxe and `RustAST`. It records only meaning that Rust syntax must not rediscover,
  including representation, move/copy/clone/borrow behavior, null handling, boundary conversions,
  runtime needs, required bounds, and exact source locations. Do not copy a whole-function C-style
  IR such as the sibling `haxe.c` `HxcIR` by default: Rust already provides structured control flow,
  typed enums, ownership checks, borrows, and automatic cleanup, so a second block/instruction/type
  model would duplicate both the typed Haxe input and `RustAST`. Revisit a fuller function model only
  through a `thinking:xhigh` design bead with concrete failing fixtures showing that whole-function
  ownership, async/exception cleanup, or passes that repeatedly recover meaning from generated Rust
  nodes cannot be made reliable in the bounded plan plus structural Rust AST. Start any such work as
  a narrow per-function pilot, not a compiler-wide rewrite.
  Before adding a saved plan field or temporary compiler marker, name the exact source fact that
  would otherwise be lost, use a closed typed choice with the smallest useful payload, name one
  producer and one lowering consumer, and define when the value stops being legal. Fail on malformed,
  duplicate, missing, or unused decisions; unsupported source must receive an exact source diagnostic.
  Saved-decision replay gotcha: a Haxe default value, read-only static initializer, or base constructor
  body may intentionally be emitted at several Rust sites. A source byte range cannot distinguish
  those generated copies. Register a replayable declaration expression only after typed analysis finds
  a real use that lowering will emit; an unused default or read-only static declaration must create no
  action. Derive the replay family from the declaration owner (constructor body, method default,
  constructor default, or read-only static) through one shared typed helper; do not build it from the
  caller's current module or from separately spelled strings in analysis and lowering. Store that
  family on the saved action and require every emitted copy—including the first—to present the same
  family plus a stable generated-site identity. Count the first site as the one normal use and later
  sites as explicit replays; using the decision twice at the same generated site must still fail. Do
  not loosen the ordinary one-use check for source expressions that are not deliberately replayed.
  Run source-only validity checks, such as scoped-borrow escape detection, on the complete typed Haxe
  snapshot before Rust AST construction. Do not let invalid source enter a later conversion and replace
  the useful Haxe error with an unrelated internal lowering failure.
  Haxe typed-class body gotcha: `ClassType.constructor` is stored separately from `fields` and
  `statics`. Any analysis that claims complete executable-body coverage must scan the constructor
  explicitly; otherwise constructor-only conversions or runtime requirements disappear before lowering.
  Saved Dynamic source-shape gotcha: construct the type spelling, carrier kind, owned-value kind, and
  copy/clone choice as one opaque fingerprint from the actual Haxe `Type`; do not expose a factory that
  accepts those facts independently. The saved decision must name the same exact source location as
  its action.
  Anonymous borrowed-field gotcha: runtime anonymous records own values and read them back by exact
  stored Rust type. Reject fields declared with `rust.Ref<T>`, `rust.MutRef<T>`, `rust.Slice<T>`,
  `rust.MutSlice<T>`, or `rust.Str`, including nullable forms and ordinary non-core Haxe abstracts
  around either the field or complete record, until a guard-bound read API can preserve the lifetime.
  Use one applied-type-aware recognizer for both representation and borrow-region analysis. Detect
  recursive types by their active instantiated identity instead of a fail-open depth limit, and stop
  at unrelated `@:coreType` abstracts rather than blindly following them. Storing an owned value
  while reading a borrowed carrier, or storing the short-lived reference, is not a valid shortcut.
  Transparent callable-target gotcha: representation and no-hxrt source analysis must share one helper
  that unwraps metadata, parentheses, and only casts between identical function types. This keeps
  cast-wrapped immediate enum constructors as call syntax and preserves exact `Sys`/`Type`/`Reflect`
  operation errors without hiding type-changing casts or stored functions.
  Expression-build gotcha: never call `compileExpr` speculatively and then discard the result before
  compiling the same source expression again. Besides duplicated compiler work, that can consume one
  saved boundary action twice even when generated Rust contains only one expression.
  The printer only formats the already selected Rust structure. Cover each admitted choice with a
  focused generated-shape test and a runtime test when behavior can change.
  Central exhaustive `RustAST` child traversal and modest pass-result/final checks are worthwhile
  follow-ups as the tree and pass list grow, but migrate them separately and preserve current pass
  order/output. Do not bundle that infrastructure with an unrelated lowering or runtime behavior fix.
- Structural trait/impl gotcha: generated traits and impls must use `RTrait` / `RImpl` with typed
  generics, trait paths, target types, where predicates, receivers, signatures, and associated items.
  Every body-transforming pass must recurse into trait defaults, impl methods, and non-null associated
  constant initializers, while declaration policy must traverse paths through `RustPathAnalysis`.
  Trait associated types are declarations and cannot have defaults on stable Rust; trait-impl
  associated types are definitions and therefore require a value but reject declaration bounds.
  Print a definition's `where` clause after `= Value` so `-D warnings` does not reject deprecated GAT
  syntax. Model relaxed sizing as the dedicated `GenericRelaxedSized` state: only type-parameter and
  associated-type declaration bounds admit `?Sized`; never generalize it to `?Trait`, supertraits,
  trait objects, or unproven where-clause subjects. For `@:rustImpl`, parse the metadata trait path
  and optional target type immediately; only the explicitly supplied inner body may remain a
  metadata-owned `AssocRaw` fragment. Its positional form accepts exactly one marker string or two
  strings, and the closed path parser must preserve stable forms such as trailing generic/input
  commas and signed decimal const arguments. Never rebuild an impl header with a compiler mini-printer.
- Rust identifier keyword gotcha: `RustNaming.isKeyword` includes backend-reserved legal identifiers
  (`std`, `core`, and `alloc`) for source-name allocation. Grammar validation must use
  `RustNaming.isRustKeyword` so structural paths accept those real crate segments while rejecting the
  complete Rust 2021 strict/edition/future-reserved keyword set.
- Keep generated Rust rustfmt-clean: avoid embedding extra trailing newlines in raw items and always end files with a final newline.
- Lint hygiene policy (default): snake_case all emitted members + locals/args, trim code after diverging ops (`throw/return/break/continue`), omit unused catch vars / unused `self_` params, and add crate-level `#![allow(dead_code)]` to keep `cargo build` warning-free.
  - Rust lint gotcha: emit `loop { ... }` instead of `while true { ... }` to stay warning-free under `#![deny(warnings)]` (`while_true`).
  - Stub trait methods that `todo!()` must use `_` argument patterns to avoid `unused_variables` under `#![deny(warnings)]`.
  - Enum-match gotcha: avoid emitting wildcard `unreachable!()` arms when the match is already exhaustive (Rust warns with `unreachable_patterns`).
  - Return-lowering gotcha: never emit `return <expr>` when `<expr>` is statically diverging (`todo!()`, `panic!()`, `hxrt::exception::throw(...)`).
    Emit the diverging expression directly; `return <diverging expr>` triggers Rust `unreachable expression` warnings.
  - RAII underscore-binding gotcha: a named leading-underscore binding such as `_guard` is an
    intentional lifetime boundary, not equivalent to Rust's discard pattern `_`. Statement cleanup
    must retain it even when it is never read; rewriting `let _guard = lock()` to `let _ = lock()`
    drops the guard immediately and can remove synchronization or other destructor-scoped behavior.
  - Nullable-array indexing gotcha: indexing `Array<Null<T>>` through the checked Rust array API produces
    `Option<Option<T>>`. Lower the Haxe-visible nullable result with typed `Option::flatten()` instead of a
    manual `Some(v) => v, None => None` match; the native combinator is clearer and remains clean under
    rolling-current Clippy.
  - Array-literal coercion gotcha: compile every non-empty literal element once in source order, preserve
    required clone/reuse semantics on that source value, and then coerce it through the literal's unified
    `Array<T>` element contract before emitting `vec![]`. In particular, non-null values in
    `Array<Null<Primitive>>` must become `Some(value)` while source `null` remains `None`.
  - Empty-record gotcha: a zero-field anonymous object must allocate and return its `HxRef<Anon>` directly.
    Do not acquire an empty `borrow_mut()` initialization guard; cleanup can turn the unused guard into
    `let _ = value.borrow_mut()`, which is rejected by Clippy because synchronization guards must not be
    silently discarded.
  - Anonymous-record shape gotcha: never choose an owned/native representation from field names alone.
    In particular, an ordinary Haxe `{ key, value }` record is still a shared mutable reference value and
    must use `HxRef<Anon>` with Haxe reference equality. If a Rust-first API needs an owned pair, expose a
    distinct nominal `rust.*` facade; native map iterators must bridge their items back into the ordinary
    anonymous-record representation.
  - Anonymous-field Dynamic-storage gotcha: generated literals, assignments, and constant-name
    `Reflect.setField` calls must convert the source through the compiler's saved Dynamic action and call
    `set_dyn`; do not hide that conversion in generic `Anon::set<T>`. Preserve `Option<T>` or another
    exact Rust carrier only for a concretely typed field whose typed reads request that carrier. A field
    declared `Dynamic` keeps ordinary Haxe null behavior, so `None` becomes Dynamic null rather than a
    boxed Rust `Option` value.
  - Structural-iterator gotcha: field names and function signatures alone do not make an anonymous value
    a native iterator. Reserve `hxrt::iter::Iter<T>` for Haxe's method-shaped `Iterator<T>` contract
    (`FMethod`); a mutable record with `FVar` callbacks named `hasNext` / `next` remains `HxRef<Anon>`.
    When reading a function-valued anonymous field, clone the typed callback in a bounded read scope and
    drop that guard before invocation so the callback may safely mutate the same record through an alias.
  - Array-backed iterator boundary gotcha: inline `Array.iterator()` and `Array.keyValueIterator()`
    expose typed `haxe.iterators.ArrayIterator<T>` / `ArrayKeyValueIterator<T>` constructors, which
    `hxrt::iter` replaces, so the upstream classes are not emitted. Classify those finite canonical classes by typed package/module/name
    identity: values map to `hxrt::iter::Iter<T>`, while key/value items map to the ordinary shared
    `HxRef<Anon>` record representation. Iterator argument coercion must clone only when later reads require
    shared cursor reuse. If a source generic exists only inside a structural type whose Rust shape erases it,
    recover the already-specialized Haxe call type and emit an explicit Rust generic argument; applied and
    declaration type-parameter `ClassType` objects may be distinct references, so compare their stable typed
    pack/module/name identity rather than object identity.
  - Lazy nominal-iterator boundary gotcha: do not generalize the finite array lowering into eager
    collection for every class that structurally satisfies `Iterator<T>`. Canonical iterators such as
    `DynamicAccessIterator<T>` snapshot keys but read live values in `next()`, so eager materialization
    changes Haxe semantics. When a generated nominal iterator crosses the method-shaped structural ABI,
    retain the same source object and use the narrow callback-backed `Iter<T>` path; keep ordinary
    vector-backed iterators on the unboxed fast path. Haxe abstract/inlining may hide reusable locals
    behind `TCast`, so ownership checks must peel transparent casts without globally reclassifying
    unrelated expression-shape checks or adding needless last-use clones.
  - Dynamic-runtime gotcha: prefer typed `std/hxrt/*` extern wrappers over raw `untyped __rust__` for runtime APIs returning `Dynamic`
    (example: `haxe.Json.parse`, `sys.thread.Thread.readMessage`) to avoid unresolved monomorph warnings.
  - Unresolved-monomorph fallback policy:
    - Portable accepts a type that Haxe left open: its values are only null or an empty array (`f(null)`, `{a: null}`).
    - Metal code **errors by default** on unresolved monomorphs (avoid silent runtime-dynamic degradation).
    - Framework/upstream stdlib internals may still fall back to `Dynamic` as a compatibility bridge.
    - Escape hatch: `-D rust_allow_unresolved_monomorph_dynamic`.
    - Std warning audit switch remains: `-D rust_warn_unresolved_monomorph_std`.
  - Unmapped `@:coreType` fallback policy mirrors unresolved monomorphs:
    - User/project code errors by default; framework/upstream std may fallback to `Dynamic`.
    - Escape hatch: `-D rust_allow_unmapped_coretype_dynamic`.
    - Std warning audit switch: `-D rust_warn_unmapped_coretype_std`.
  - Contract diagnostic anchoring gotcha: profile-policy warnings/errors must resolve to **user project source positions**
    whenever possible. Do not anchor contract diagnostics to upstream/framework std module files just because the diagnostic
    message mentions those module names.
- Untyped data gotcha: `hxrt::anon::Anon` is the only record type, also for `haxe.Json.parse` and `sys.db`
  rows; do not add a second one. Giving untyped data a declared type (`var item:Item = haxe.Json.parse(text)`)
  goes through `RustCompiler.untypedDataReader`: a generated function converts typed-array fields once, in
  place, so all users of the record share them. Convert only records made by `Anon::untyped()` (JSON, rows)
  and arrays that nobody else holds: replacing an array in a record that Haxe code made broke that record. Plain fields convert when they are read (`Anon::get`). A
  top-level untyped array becomes a new typed array. Haxe does not check the data, so a wrong value throws
  when it is read; use `haxe.Json.parseValue` with validators for input you do not control.
- Dynamic field-update boundary: ordinary runtime `Dynamic` field get/set is supported, but compound assignment and prefix/postfix updates are intentionally unadmitted because the payload's numeric/string kind exists only at runtime. Do not add broad runtime dynamic-operator dispatch or assume a payload type from the RHS; decode to a concrete type at the boundary and keep downstream updates typed. Do not describe ordinary safe-Rust `Dynamic` boxing/downcasts as memory-unsafe: the real costs are runtime type failure, allocation, weaker optimization, and less idiomatic output. Reserve memory-safety warnings for explicit raw/unsafe/native authority.
  - Semantic-diff oracle gotcha: `haxe --interp` is not a valid oracle for threaded `sys.thread.EventLoop` / `haxe.EntryPoint` / `haxe.MainLoop` behavior on this target. Use Rust-target snapshot/example smoke for those contracts and downgrade docs accordingly instead of forcing a false semantic-diff parity claim.
- The generated crate normally includes the bundled runtime crate at `./hxrt` and adds `hxrt = { path = "./hxrt" }` to `Cargo.toml`.
  The exception is proven `-D rust_no_hxrt` output, which must omit the bundled runtime and pass the no-runtime guard.
- Process-environment mutation safety gotcha: Rust cannot generally make process-wide environment
  mutation safe on non-Windows hosts after threads or foreign libraries may read the environment.
  Keep `Sys.putEnv` experimental for stable admission and document it as a provably single-threaded
  startup operation on those hosts. Do not "solve" this with a mutex that guards only hxrt calls;
  foreign/runtime readers do not share that lock. Prefer child-process-specific environment APIs in
  concurrent production code.
- For class instance semantics, the current runtime implementation uses a thread-safe heap
  (`HxRef<T> = Arc<HxCell<T>>` with `RwLock` interior mutability); this representation is not public API:
  - concrete calls use `Class::method(&obj, ...)` where methods take `&HxCell<Class>`
  - polymorphic base/interface calls use trait objects (`HxDynRef<dyn ...>`) and `obj.method(...)` dispatch
  - exception: a `@:rustStruct` final class (`analyze/RustStructPolicy.isRustStruct`) is a plain
    `#[derive(Clone, Copy, Debug)]` struct with `self`-by-value methods, called as `Class::method(value, ...)`
    (see `docs/value-structs.md`). In metal it may have `var` fields: a method that changes a field takes
    `&mut self` (`analyze/RustStructMutation` decides which), and every write target and `&mut` receiver
    comes from `RustCompiler.compileStructPlace`, which fails closed, because rustc silently accepts a
    write to a temporary copy. Haxe's typer rewrites `p.pos.x += v` into a copy (`var fh = p.pos;`);
    `RustStructMutation.withoutFieldHolders` undoes that for every consumer, and lowering stops on a
    leftover holder. `analyze/RustStructValidator` rejects every operation that could observe
    copying (`==`, null, Dynamic/generic storage, reflection, writes outside the admitted places) before lowering, and
    `RepresentationDecisionAnalyzer.rejectStructDynamicCrossing` rejects every recorded Dynamic crossing
    of a struct value. Shape predicates that bypass the representation plan (`isHxRefValueType`,
    `isCopyType`'s fallback, `canUseNullClassReferenceDefault`, field-read clones) exclude struct classes.
    The reference-type constructors (`rustHxRefType`, `rustRcType`, `rustRefCellType`) fail closed with an
    internal compiler error when handed a struct type, so a new reference-shaped path cannot silently
    wrap a struct; placeholders for struct fields use the generated side-effect-free `__hx_zeroed()`.
  - inferred value structs (haxe_rust-bvhj): `RustStructValidator.infer` runs after the explicit check
    and accepts ordinary immutable classes; `RustStructPolicy.isRustStruct` then answers true for them
    too. A rule that must stay an error only for opted-in classes uses `isExplicitRustStruct`. In
    inference mode a rule violation never stops the walk: `use(message, pos, types, classes)` must name
    the struct types it is about, or every candidate is rejected (`unattributed` in the report). When
    representation analysis finds a Dynamic crossing of an inferred class, the compiler rejects the
    class (`rejectLate`: only the field fixed point, no second program walk) and reruns the analysis
    instead of failing the build; treat each such rerun as a validator gap and add the missing rule.
    Index writes (`a[i] = v`) on arrays holding a candidate reject it, because Haxe fills a gap past
    the end with `null`; only a local read-modify-write or an append is allowed, and only while no array
    of the class is shortened anywhere.
  - inferred Clone structs (haxe_rust-weqr): an inferred class may also hold enum abstract and
    value-enum fields (`RustStructValidator.isValuePayloadType`). `RustStructPolicy.isCloneStruct` then
    says it is a `Clone` struct, not `Copy` (source kind `clone_value_struct`: owned value, moved on its
    last use, cloned when Haxe reads it again). Never read `isRustStruct` as "is Copy": shape predicates
    that copy use `isCopyStructType`. Its methods take `&self`, so receivers go through
    `compileCloneStructBorrow` and field reads through `compileCloneStructFieldRead` (a field of a place
    is cloned, a field of a temporary moves out). A lowering path written for String fields of `HxRef`
    classes (`&recv.borrow().field`, as in `format!` arguments) must check for a struct owner first.
    Strings: in portable a struct may hold `String` and `Null<String>` fields (directly, through an enum
    abstract over String, or in an enum payload), because `HxString` is shared immutable text and a copy
    is a reference-count increment (haxe_rust-j7q4). Where Strings are Rust `String`s (metal, or
    portable with `-D rust_string_non_nullable`) such a class stays shared (`holdsString`, gated on
    `cheapStringCopies`): each copy allocates, and the struct measured up to 2x slower when elements are
    iterated or a local is reused, until metal reuse sites borrow (haxe_rust-rs4h). Explicit `@:rustStruct` keeps the Copy-only field rule.
- For field assignment on `HxRef` (`obj.field = rhs`), evaluate `rhs` first, then take `borrow_mut()` (otherwise `RefCell` will panic at runtime when `rhs` reads other fields).
- Borrowed `this` gotcha (haxe_rust-epo4): an instance method or super thunk lowers `this` to its
  borrowed `self_: &HxRefCell<T>` argument. It emits `let __hx_this = self_.self_ref()` only when
  `analyze/ThisReceiverUse.needsOwnedReference` finds a use that needs an owned `HxRef<T>`: a value
  position, a closure capture, a bound method value (including a `dynamic` method read or assigned as
  a value), an extern member, or an async body. If a new lowering path needs `this` as an owned
  handle, the analyzer must classify its typed shape as owned. Never clone the borrowed reference or
  pass `self_` where an `HxRef` is required.
  One read guard (`let __b = self_.borrow()`) serves several `this` field reads only inside an
  expression that `ThisReceiverUse.sharedReadGuardFieldCount` admits: operators, literals, plain
  scalar locals, and physical `Int`/`Float`/`Bool` fields of `this`. Do not extend it to calls,
  property getters, captured cells, `Dynamic` operations, or fields of other objects. A second read
  lock on an alias of `this` can deadlock behind a queued writer.
- For void Haxe functions, don’t emit a tail expression just because the last expression has a non-void type (e.g. `OpAssign` is typed as the RHS); pass the expected return type into block compilation to decide whether a tail is allowed.
- Escape hatch policy: **apps/examples should not use `__rust__` directly**. Put injections behind Haxe APIs in `std/` and keep examples “pure”.
  - Repo enforcement: `-D reflaxe_rust_strict_examples` (used by `examples/**` and `test/snapshot/**`).
  - Opt-in user enforcement: `-D reflaxe_rust_strict`.
  - Narrow exception: `@:rustAllowRaw` can authorize a single low-level abstraction module under strict boundary enforcement, but it must stay small, documented, and never be used to bypass `metal` / `@:rustMetal` raw-fallback restrictions.
  - `rust.metal.Code.expr/stmt` is a scoped raw bridge, not a normal app-facing DSL. Project-local direct use must be in an owning class tagged `@:rustAllowRaw`; framework/compiler-owned use is allowed via resolved framework roots. This still emits raw `ERaw`, so metal-clean and `@:rustMetal` policy can reject it unless fallback is explicitly enabled for the fixture.
  - `@:rustImpl(..., "fn ...")` body strings are a narrow trait-impl metadata escape for local generated types, not the long-term app authoring model for common Rust trait patterns. Prefer Haxe interfaces, `@:rustGeneric`, typed extern islands, or future typed trait metadata when the Rust shape is common and inspectable.
- `__rust__` can be called without a prefix as `untyped __rust__("...")` (like Elixir’s `untyped __elixir__`). `reflaxe.rust.macros.RustInjection.__rust__` is an optional macro shim that:
  - keeps a typed callable surface (no `untyped` at callsites)
  - supports Reflaxe `{0}` placeholder interpolation with varargs (`RustInjection.__rust__("foo({0})", arg0)`)
- Reflaxe injection gotcha: `TargetCodeInjection.checkTargetCodeInjectionGeneric` returns an empty list when the injected string has no `{0}` placeholders. The compiler must treat that case as “literal injection string”.
- Macro-injection source-location gotcha: a macro that returns another injection macro call must forward the
  user callsite through every expansion layer with Haxe's special `@:pos(callerPos)` metadata. Assigning
  only `Expr.pos` is insufficient for the nested macro invocation and can leave typed `__rust__` nodes
  anchored in `src/reflaxe/rust/macros`. Keep the exact `rust.metal.Code.expr/stmt` line assertions in
  the metal-policy harness when changing either macro layer.
- `rust.Ref<T>` / `rust.MutRef<T>` use `@:from` (typically lowered to `cast`) so Haxe typing can pass `T` where refs are expected; codegen must still emit `&` / `&mut` even when the typed expression becomes `TCast(...)`.
  - Ref-arg coercion gotcha: `Dynamic -> Ref<Dynamic>` must not route through a runtime downcast to
    `&Dynamic`; the call-argument layer should borrow the original `Dynamic`. For `Ref<String>`,
    preserve required Rust `String` -> `HxString` bridges in return/helper coercions, and skip
    borrowed inner string wrapping only when the source expression already lowers to
    `hxrt::string::HxString`.
  - Ref-to-Dynamic gotcha: `rust.Ref<T>` is a temporary `&T`, so never put that reference token into
    `Dynamic`. Copy a proven Copy inner value or clone a known concrete Clone inner value, and use the
    inner Haxe type for runtime boxing/type IDs. A generic inner type without a proven bound and a
    non-clone native handle must fail at the exact Haxe call/storage expression before Rust AST
    construction, with a direct explanation instead of a later internal compiler error.
  - Framework open-generic Dynamic gotcha: target std helpers are intentionally outside the
    application saved-action snapshot, but a reviewed helper may box its own `T`. Admit that generated
    path only when `T` is a direct parameter of the current framework class and its structural
    `@:rustGeneric` declaration already includes `Clone + Send + Sync + 'static`, exactly matching
    `Dynamic::from`. Record it as a compiler/framework action. Never use this exception for application
    source, nested open types, borrowed values, or parameters whose required Rust bounds are missing.
- Rust naming collisions across inheritance must preserve base-field names: assign names in base→derived order and only disambiguate derived names against already-used base names.
- Keep a concrete entry point for each inherited method. A class trait can supply a shared body when the method calls other methods on `this` and has no other receiver use. Call through `self` so child overrides remain visible. Omit the trait forward only for the exact slot providing the default. Keep `super` thunks and concrete bodies that need the child cell. A Haxe field with no type parameters can still declare a Rust lifetime through `@:rustGeneric`. Preserve explicit Rust signatures when choosing the body and checking its callees. See `inheritance_inherited_method` and `inherited_generic_method_bounds`.
- Concrete inherited bodies can reference private base helpers from child modules. Share the nearest-base-first body selection between visibility analysis and emission. Scan selected bodies with the child as caller, exclude overridden bodies, and apply emission eligibility after source ownership is initialized. Non-emitted extern children must not widen base helpers, and warm requests must reset the detached owner/member keys.
- Generic methods through a parent class or an interface (haxe_rust-1adt): a Rust trait object cannot hold
  `accept<R>`, so the trait keeps it with `where Self: Sized`, and a call through the trait object uses
  `__hx_call_accept` from `RustCompiler.genericCallItems`. That method matches the object's type id, borrows the
  object as its own class (`HxToString::__hx_any`) and calls the class's typed method. The list of classes is
  in the `hx_box` module, which is written on every request; never put it in a class's own module, because a
  new subclass in another file would not rebuild that. An argument typed as an interface or a parent class
  takes the call's own types (`Visitor<Int>`, not the method's `Visitor<R>`).
  Only methods that the program calls on a value of that type get an entry (`GENERIC_CALL` in the scan of bodies).
  A class parameter that the interface does not show, or of which the class asks more than the interface does, is
  matched with the objects that the program makes (`closedCreations`). Lower the open type first and then put in
  the Rust types (`RustTypeSubstitution`): `Null<H>` with `H = String` is `Option<HxString>` there, not `HxString`.
- A kept enum can name a class that Haxe's dead-code elimination removed. `DceLiveness.namedInEnums` puts that class
  back as an empty struct, because the Rust enum needs the type (haxe_rust-ygkp).
- A field of type `T` without a value (haxe_rust-7okb): only `new Slot<Int>()` starts the fields of `Slot`, so the
  `Start` need of a class's own fields travels along `new` and not along `extends` or a type mention
  (`GenericNeedAnalyzer`, `startsInside`). A child has the fields of its parents and asks for itself.
- Class trait chain (haxe_rust-1gkw): when `B extends A` and both have class traits, `BTrait` takes `ATrait` (with `A`'s type arguments as seen from `B`) as its first supertrait and declares only `B`'s own field accessors, methods no ancestor declares, and covariant overrides; `__hx_type_id` lives on the root-most class trait. Rust then upcasts `dyn BTrait` to `dyn ATrait` by itself. Repeating inherited members on `BTrait` makes every call through a `B` value ambiguous (E0034). A root-most class trait (its parent has none) still includes inherited methods: `impl ATrait for RefCell<C>` must implement `foo` even if `A` inherited it, so emit base-trait impl methods from the base trait surface (declared + inherited), not just `baseType.fields.get()`. `classTraitMethodSlot` is the single decision for which trait declares a method and under which name; trait declarations, impls, and calls through class trait objects must all use it.
- Covariant override gotcha: `Mid.dup():Mid` over `Root.dup():Root`, where Mid has subclasses, is declared on `MidTrait` under a separate name (`__hx_as_mid_dup`) because a Mid-typed call must return `dyn MidTrait`. `impl RootTrait` returns the same override's result, which Rust upcasts at the return. A nullable `HxDynRef<dyn MidTrait>` is a plain struct and never upcasts by itself: convert it through `as_arc_opt()` (`classTraitObjectCarrierUpcast`).
- Inherited generic-interface gotcha: Haxe records an `implements IFace<T>` edge on the class that declares it; a subclass does not repeat that edge in `ClassType.interfaces`. Because each emitted subclass has its own physical `HxCell<Subclass>` Rust type, collect interfaces across the superclass chain, compose both superclass and interface-parent type arguments in the descendant context, and emit the corresponding trait impl on the child. A trait impl for `HxCell<Base<T>>` cannot satisfy `HxCell<Child>`.
- Field compound-update gotcha: Haxe resolves the receiver and captures the current field value before evaluating the RHS. The RHS may mutate the same field, so concrete and base-typed polymorphic lowering must bind an owned current value first, end any scoped read borrow, then evaluate the RHS and write. A base-typed value is a Rust trait object and must use the generated typed getter/setter contract. For a concrete String field, clone the captured current value only when the RHS may have effects; a local/literal RHS may retain the borrow-based formatting fast path because evaluating that value cannot mutate the receiver. Preserve assigned/old/new expression results and do not add a runtime field registry or dynamic handle for this compiler-known contract.
- Static field-update gotcha: mutable static storage is hidden behind generated lazy-cell getter/setter functions, so a static read is not a Rust lvalue. Lower compound assignments as typed getter → RHS → direct operation → typed setter, with the getter capturing the current value before an RHS that may mutate the same static. Numeric prefix/postfix updates use the same storage contract. Preserve assigned/old/new Haxe expression results; do not add another global registry or runtime API.
- Static property-accessor gotcha: Haxe normalizes `static var value(get,set)` reads, writes, compound assignments, and prefix/postfix updates into typed `get_value` / `set_value` calls before backend expression lowering. Preserve those typed calls and setter-result semantics; do not reinterpret them as raw static storage or add property-specific runtime dispatch.
- Array element-update gotcha: `Array<T>` indexing lowers through typed get/set methods and is not a Rust place expression. For Copy-like numeric compound or prefix/postfix updates and `Array<String>` append assignment, evaluate the array then index once. Compound assignment must also capture the current element before evaluating the RHS, because the RHS may mutate the same slot. Use the existing array storage and typed String-formatting paths, preserve Haxe's assigned/old/new expression result, and avoid cloning a newly appended String when the assignment result is unused. Do not add an array-specific runtime update helper for this compiler-known operation.
  - Anonymous field-update gotcha: non-flattened structural objects use the typed `hxrt::anon::Anon` get/set contract. For admitted Copy-like compound updates, capture the object and current typed value before the RHS, end the read borrow, then evaluate and write. This is an ordering fix on the existing anonymous-object boundary, not authority to add generic runtime operator dispatch or admit non-Copy anonymous compound operators.
  - Anonymous field-read lifetime gotcha: optional and function-valued reads keep a runtime read guard in a generated block. If the record receiver is a method call, class-field read, or another temporary expression, bind that receiver and the owned field result to generated locals. This makes the guard end before Rust drops the receiver. Required non-function reads can keep the direct `receiver.borrow().get(...)` chain because that expression does not retain the guard.
- `super.method(...)` compiles via per-base “super thunk” methods on the current class (`__hx_super_<base_mod>_<method>`), so base implementations can run with a `&RefCell<Current>` receiver.
- Self-arg naming: treat `TSuper` as “uses receiver” so functions that call `super.*` don’t emit `_self_` but still reference `self_`.
- Accessor naming for backing fields: when a field name starts with `_` (e.g. `_x`), avoid Rust `non_snake_case` warnings and collisions by mapping accessor suffixes to `u<count>_<name>` (e.g. `_x` → `u1_x`), rather than stripping underscores.
- Exceptions/try-catch: implemented via `hxrt::exception` using a panic-id + thread-local payload.
  - `throw v` → `hxrt::exception::throw(hxrt::dynamic::from(v))`
  - `try { a } catch(e:T) { b }` → `match hxrt::exception::catch_unwind(|| { a }) { Ok(v) => v, Err(ex) => ...downcast chain... }`
  - Dynamic-throw gotcha: if the thrown expression is already `Dynamic`, do **not** box it again with `hxrt::dynamic::from(...)`.
    Double-boxing turns a `Dynamic` payload into `Dynamic<Dynamic>` and breaks catch-path reflection/field access.
  - Nested catch-unwind gotcha: panic-output suppression in `hxrt::exception` must be depth-counted (not boolean).
    Inner `catch_unwind` frames can otherwise re-enable panic-hook output too early and leak noisy `Box<dyn Any>` lines
    even when throws are correctly caught by an outer frame (observed with socket `readLine` + server/client wrappers).
  - A catch of a class or interface asks the thrown object (`hxrt::dynamic::try_ref`), so it matches whichever type the object was thrown as; other catch types are an exact downcast. The caught class must be an object target (`isObjectTarget`), or its objects do not answer. A generic catch type (`Box<Dynamic>`) does not match yet (haxe_rust-6p2b).
- Array read gotcha (haxe_rust-t5b4): never index Rust array storage directly for a Haxe read; a position outside panics and `catch` cannot receive it. Use `arrayElementOrMissing` and `compileArrayIndex`. It gives `unwrap_or_default()` for types whose Rust `Default` is the Haxe answer (null or zero). A Rust `String` is not one of them: its default is `""`. Keep `get_unchecked` only where the index is proven inside.
- Null of trait objects (haxe_rust-odta): portable stores an interface or a class with subclasses as `HxDynRef<dyn T>`, whether or not the source says `Null<T>`; metal keeps `HxRc<dyn T>`, which has no null, for the plain type. Ask `isNullableTraitObject(type)`, not `isNullType(type)`, when the question is "can this Rust value hold null". Rust upcasts `Arc<dyn Child>` by itself but never the `HxDynRef` around it, so every conversion goes through `coerceExprToExpected` or `objectUpcastArms`, and null passes through it. Never build `Option<HxDynRef<..>>`, except where generic code declares `Null<T>` or an enum such as `haxe.ds.Option` holds the value.
- Object cast gotcha (haxe_rust-h906): Haxe also inserts casts itself (`{owner: pet}` with `owner:Named`), so a cast between two class or interface types goes through `objectCastKind`. A cast that is not to a parent type asks the object (`hxrt::hxref::cast_ref`) and throws when it does not fit. A cast to a parent type that has no null in Rust (`HxRc<dyn Root>`) stays unconverted and its destination converts it, so a null survives (metal only since haxe_rust-odta); only a receiver converts at the cast (`convertReceiverUpcast`). Decide which Rust type a value already has with `carrierSource`, never by looking through every cast, and never keep a second copy of the source: a field write once ran it twice.
  - Portable runtime error-string gotcha: portable Haxe `String` lowers to `hxrt::string::HxString`,
    while metal may use native Rust `String`. A portable `hxrt` helper that throws a Haxe String must
    box `HxString`; boxing native `String` makes `catch (message:String)` miss and rethrow the error.
- Spawned-thread lifecycle gotcha: registry removal must be owned by an RAII guard covering both the
  job and its optional EventLoop. Ordinary cleanup after a callback is skipped by Haxe throws and Rust
  unwinds, leaving a dead thread addressable and leaking its queue.
- EventLoop transition gotcha: advance/reinsert repeating timers before invoking callbacks, outside the
  scheduler lock. A callback throw must not silently delete its repeat; self-cancel must still remove
  the pre-rescheduled entry. `runPromised` must validate and consume exactly one prior `promise` before
  enqueue, rejecting underflow without changing queue state.
- Async admission gotcha: typed lowering, successful snapshots, and working examples establish a
  usable preview shape, not an owned task lifecycle. Keep `rust_async`, its metadata aliases, and its
  build switch experimental until task panic/Haxe-throw mapping, cancellation/join/drop, resource
  release, shutdown, bounded-worker ownership, nested-runtime behavior, and runtime-adapter isolation
  are explicitly designed and tested. Do not grow an executor/framework merely to claim stability;
  either prove the narrow lifecycle contract a real workload needs or keep the surface out of the
  stable-major admission set.
- Reflection registry gotcha: Haxe runtime names use `package + declaration name`; a secondary type's
  containing module is not part of its runtime name (`sample.Secondary`, not
  `sample.Primary.Secondary`). Keep admitted `Type.resolveClass` / `resolveEnum`, dynamic name lookup,
  and enum-constructor listing in a deterministic compiler-generated closed registry. Do not add an
  open-world reflection VM/registry to `hxrt` for declarations the typed compilation already knows.
  Activate the generated registry only when an emitted class body actually uses an admitted dynamic
  lookup; typing an unused upstream std helper must not add dead registry tables to unrelated crates.
  `Class<T>` / `Enum<T>` carriers lower to `u32`; when upstream std keeps such a carrier statically
  typed as `Dynamic`, compiler lowering must downcast the existing box exactly once. Unsupported
  dynamic construction must be rejected at application callsites or throw catchably from retained
  framework branches—never emit `todo!()`, a fake null, or an anonymous-object substitute.
- To include external crates and hand-written Rust modules for demos/interop, use `-D rust_cargo_deps_file=...` + `-D rust_extra_src=...` (the compiler copies `*.rs` into `out/src/` and emits `mod <file>;` in `main.rs`).
- Prefer framework-driven metadata over `.hxml` wiring when possible:
  - `@:rustCargo(...)` declares Cargo deps from Haxe types.
  - `@:rustExtraSrc("path/to/file.rs")` / `@:rustExtraSrcDir("path/to/dir")` lets framework code ship Rust modules without requiring apps to set `-D rust_extra_src=...`.
  - For std overrides that need complex backend-specific setup (for example DB driver connection builders),
    prefer moving Rust-heavy constructors into typed extern modules (`std/hxrt/**` + `@:rustExtraSrc`) rather than inline `untyped __rust__` in Haxe methods.
- Rust module names must avoid keywords (e.g. class `Impl` becomes module `impl_`).
- Nested module output migration: `-D rust_nested_modules` emits package-shaped Rust source paths and nested `mod` declarations. Generated references should use canonical nested `crate::foo::bar::baz::Type` paths; root flat alias modules remain only as a compatibility bridge for handwritten extra Rust/raw snippets that still refer to `crate::<flat_module>::...`.
  - Rust module topology gotcha: a package segment can also be a generated file-backed module (`sys.Sys` plus `sys.io.Stdout`, or `demo.Domain` plus `demo.domain.Widget`). In that case, the parent must be declared as `pub mod sys;`/`pub mod demo;`, and the generated `sys.rs`/`demo.rs` file must declare its child modules. Do not inline a file-backed parent module in `main.rs`; Rust will ignore the sibling file and generated paths such as `crate::sys::Sys` will fail.
- Rust keyword escaping must include reserved keywords like `box` (Rust 2021); keep `RustNaming.KEYWORDS` / extra-src keyword checks in sync.
- Generics: Rust rejects unused type params on structs; emit a `PhantomData` field (e.g. `__hx_phantom`) when a class has type params not referenced by any instance fields.
- Constructors: lift leading `this.field = <arg>` assignments into the struct literal to avoid requiring `T: Default` for generic fields (and to reduce borrow-mut noise).
- Haxe desugaring/inlining introduces `_g*` temporaries; for `Array<T>` (a shared `hxrt::array::Array<T>` handle backed by Rust `Vec<T>` storage), avoid accidental moves by cloning `_g* = <local array>` initializers/assignments.
- Expected type arguments: Haxe types `Result.ok(n)` with `n:Null<Int>` as `Result<Null<Int>>` and accepts it as
  `Result<Int>`. `analyze/ExpectedTypeArguments` changes such a call or `new` in place, in the analysis's body and in
  lowering's, so both see `T = Int`. It changes a call only when each argument that mentions `T` is exactly `T`; a
  callback that returns null keeps the `HXRS-NULLABLE-TYPE-ARGUMENT` error.
- Nullable type arguments (haxe_rust-hu81): a compiled expression of type `Null<T>` is always `Option<T>`. Only as a
  type argument or in a function signature (`Array<Null<T>>`, `Map<K, Null<T>>`, `Null<T>->Bool`) is it `T::Null`
  (`hx_box::HxNullable`), so generic code and a caller with `Array<Null<String>>` share one Rust type. The need
  `GenericNeed.Nested` turns this on, and only for a parameter that some caller gives a type with its own null.
  Use `toRustTypeArgument` (not `toRustType`) wherever a Haxe type becomes a Rust type argument, `fromTypeArgument`
  where a value leaves a container, and `toTypeArgument` where one enters. Build function values with
  `functionValueTrait` and `functionValueClosure`. Write `T::Null`, not `<T as HxNullable>::Null`: Rust's derives add
  the right bound for the short form only.
- Use `Context.getAllModuleTypes()` (not `Context.getTypes()`) to enumerate generated module types for dependency closure / RTTI maps.
- Dead-code elimination and emission gotcha: the framework's own std classes and enums load from an
  ordinary classpath, so Haxe's default `-dce std` would keep all of them with every field (a one-line
  program used to emit ~6,000 lines). `RustCompiler.markFrameworkStdForDce` adds `@:dce` to every
  declaration under the library `std/` root in `onAfterTyping` (before elimination). Reflaxe compiles
  the after-typing list, which still contains removed declarations, so `RustCompiler.filterTypes` keeps
  only what the post-elimination `Context.getAllModuleTypes()` lists (`DceLiveness.keptModuleTypes`),
  the same source as the crate-root `mod` items. `@:rustExtraSrc` helpers and `@:rustCargo`
  dependencies follow `DceLiveness.isLiveOwner` instead (externs stay listed even when unused): live
  means not eligible, marked `:used`, or carrying `@:keep` in source, recorded before elimination
  because Haxe adds `:keep` to classes it removed and never marks kept externs `:used`. A helper that
  imports another helper (`crate::<module>`) pulls it in, so split helpers per owner (as the map storage
  helpers are) and let imports express helper-to-helper needs. The closure matches the plain text
  `crate::<module>`: name a sibling helper as `use crate::<module>::Item;` (a grouped
  `use crate::{a, b}` import is not seen), and do not mention another helper's module path in a comment
  unless the helper really needs it. A declaration that only a native helper
  references must carry `@:keep` with the reason in its HaxeDoc (as the `rust.tui` enums do).
  `scripts/ci/check-declared-rust-modules.js` runs for every snapshot crate and the native TCP/UDP
  metal fixtures, because Cargo ignores undeclared `.rs` files.
- Stdlib emission model (important for “full stdlib parity” work):
  - Parity scope rule: “100% stdlib parity” refers to upstream cross-target std APIs (`Std`, `haxe.*`, `sys.*`, etc.).
    Target-specific namespaces (`cpp.*`, `js.*`, `lua.*`, `php.*`, `python.*`, `hl.*`, `neko.*`, and backend-native `rust.*`) are out of parity scope.
  - The compiler emits Rust modules for **application source** and this repo’s `std/` overrides (`isFrameworkStdFile`).
    Application source is every file outside the framework, Haxe’s standard library, and Reflaxe
    (`isApplicationSourceFile`), so every `-cp` and pure-Haxe `-lib` is emitted, as Haxe does on other targets.
  - Upstream Haxe std modules that the program uses are emitted too (`Xml`, `haxe.Template`), unless
    `-D rust_no_upstream_std` or `-D rust_no_hxrt` is set. Modules that lower to a Rust form of their own, such as
    `haxe.iterators.ArrayIterator`, stay out (`shouldEmitClass`).
  - `trace` with a position the compiler knows prints inline (`analyze/TraceCall`); any other position calls the
    emitted `haxe.Log`. The representation analysis and the lowering must both ask `TraceCall.known`.
  - `EnumValue` is an untyped value. `Type.enumIndex` and its siblings ask a value of a known enum directly
    (`analyze/EnumValueArgument`), and each enum answers only the ones the program uses.
  - Reflaxe convention policy: `haxelib.json` `reflaxe.stdPaths` is the source of truth for target std/support paths.
    Source checkout dev/test hxml must provide those paths before typing; release packaging must delegate the generic
    merge/`.cross.hx` conversion to Reflaxe build. Do not preserve stale source workflows by adding package-layout
    mirrors, symlink mirrors, or macro-time `_std` injection; those hide resolution-order bugs and make compiler code
    depend on deployment layout. Any deviation from Reflaxe conventions must be local, documented, and justified by
    a target-specific Rust runtime/package asset need.
  - Source layout policy: upstream-colliding Rust std overrides live under `std/rust/_std/**/*.hx`, matching Reflaxe-generated compiler layout.
    Dev/test entrypoints must put `std/rust/_std` on the initial classpath; do not rely on macro-time classpath injection for these modules.
  - Source/generated boundary lesson: do not make checked-in source imitate generated or deployed output just to preserve a brittle convenience workflow.
    That couples independent lifecycle stages, creates drift risk, and tends to push release/package concerns into compiler or runtime code.
    Keep the canonical source layout, generated artifact layout, and compatibility workflows distinct; validate each through the workflow that owns it.
  - Compiler-admission vs shipped-API lesson: do not describe a namespace as user-installable just because the compiler can recognize or optimize it.
    A surface is not public package API until its Haxe modules are actually shipped by the owning package or required as an explicit dependency.
    Keep docs and examples clear about whether a type is bundled here, fixture-local, externally supplied, or future family package work.
  - Packaging gotcha: release packaging uses Reflaxe build flow to flatten `reflaxe.stdPaths` into `classPath` (`src/**`), converting
    `_std/*.hx` source overrides into packaged `*.cross.hx` files. Compiler policy should not parse those generated filenames to infer std identity;
    use Reflaxe/Haxe typed module metadata for semantic module identity and use filesystem roots only for source ownership.
  - Path-alias gotcha: framework std detection must canonicalize absolute paths (`FileSystem.fullPath`) before prefix checks, otherwise
    symlink aliases (for example `/var/...` vs `/private/var/...`) can make packaged std overrides look like non-framework files and skip emission.
  - Validation gotcha: `.cross.hx` std override behavior must be validated through a real `-lib reflaxe.rust` install path (`haxelib newrepo` + `haxelib install <zip>`).
    A raw `-cp <pkg>/src` compile is not an equivalent packaging test and can resolve upstream std modules instead.
  - Governance rule: keep `docs/stdlib-provenance-ledger.json`—the historical filename for the table
    that records where each standard-library override came from—in sync with tracked
    `std/rust/_std/**/*.hx` files, keep
    `docs/portable-stdlib-allowlist.json` aligned with `test/upstream_std_modules.txt`, and run boundary guards:
    `npm run guard:upstream-stdlib-boundary` + `npm run guard:stdlib-ledger` + `npm run guard:portable-stdlib-allowlist`.
    - Preferred update flow for Tier1 list changes: edit `test/upstream_std_modules.txt`, run
      `npm run stdlib:sync:tier2`, then `npm run stdlib:sync:allowlist`, then run stdlib guards.
- `Std.isOfType` is implemented as a compiler intrinsic (exact-type check via `__hx_type_id`, plus compile-time subtype short-circuit).
- Dynamic-to-class gotcha (haxe_rust-j36d): an object is boxed as the carrier of its static type, so a
  `Dynamic` can hold `HxRef<C>`, `HxRc<dyn BaseTrait>` or an interface object for the same instance. Never
  read a class or interface back with `downcast_ref::<Carrier>().unwrap()`: use `hxrt::dynamic::to_ref`,
  which tries the exact form and then asks the object (`HxObject::__hx_convert`). The generated method
  covers only types that `RepresentationDecisionAnalyzer.addObjectTarget` saved, so a new lowering path
  that converts to a class must also reach `addCrossing`; otherwise the conversion throws a cast error.
- Runtime lock gotcha (haxe_rust-oope): a lock guard that generated code makes inside an expression lives until
  the end of the whole Rust statement. `f(b.borrow().get(0))` therefore holds the lock while `f` runs, and the
  program waits for itself for ever when `f` changes `b`. Read a runtime object through a function that takes and
  releases the lock itself (`hxrt::bytes::get(&b, 0)`), or end the read in a block of its own.
- Generic needs (`analyze/GenericNeedAnalyzer`): what generic code does with a value of type `T` decides the Rust
  bounds of `T` (`GenericNeed.Box`, `Eq`, `Text`, `Number`, `As`, `Null`, ...), and the needs travel through calls to
  the types that callers give. A new lowering that treats a `T` in a new way must seed the matching need in the
  analyzer first; the generated `src/hx_box.rs` then has the implementations. `GenericNeed.Element` is for elements of an
  `Array<T>` that becomes untyped or text; its operations are the `ELEMENTS`/`ARRAY` constants of `HxBox`.
- Type parameters in children: the body of an inherited method or constructor is emitted again in the child, where
  `T` is the child's type argument. Ask `toRustType(type)` in that context instead of testing the Haxe type for a
  parameter, and compile the arguments of a `super(...)` call as code of the class that wrote the call.
- Generic constructors (haxe_rust-sbsl): a field of type `T` has no placeholder, so its value must exist before the
  object does. Statements that come first and do not use `this` run before the object is made; literal
  field initializers may move after them. Do not move anything whose effect a program can see.
- Array conversion gotcha: an array converts to another element type only when nobody else holds it
  (`analyze/UnsharedArray`), because both names must keep sharing one array. A shared one is rejected with
  `HXRS-SHARED-ARRAY-ELEMENTS`. Text of an array never converts it: use its element operations.
- Evaluation order: Haxe evaluates the target of an assignment first, then the value. Use `targetBeforeValue` or
  `assignmentValue` when both have effects.
- Reads that can miss (`parts[1]` outside the array, a missing map key) give null only where the receiver accepts it.
  The expected type decides: go through `withNullableFieldReads`, `nullableArrayRead` and `someValue`, not a test on
  the source type alone.
- JSON text of a `Map<String, V>` is an object. A type written as JSON that mentions such a map records `LISTED_MAP`,
  so that `V` gets the conversion it needs; an unrelated map in the same program must not change.
- Enums that contain each other hold the inner value behind `HxRc` (`enumsHeldBy`), because Rust rejects a type of
  unlimited size.
- A caught exception that is thrown again keeps its original value (`haxe.ValueException`, `Exception.rethrown`), so an
  outer `catch (s:String)` still matches.
- String move semantics: many generated Rust functions take `String` by value; to preserve Haxe’s “strings are re-usable after calls” behavior, callsites currently clone String arguments based on the callee’s parameter types.
- No-hxrt string-shape gotcha: in `metal + rust_no_hxrt` fixtures, even simple Haxe string helpers
  can pull in runtime support. Concrete example: `stdout.length` lowered through
  `hxrt::string::len` in the native-process fixture. For no-hxrt assertions, prefer direct
  comparisons already proven in generated shape (for example `s == ""`) or add a typed `rust.*`
  helper plus an output-shape gate before using a string helper.
- Nullable-string gotcha: portable now defaults to nullable string mode (`hxrt::string::HxString`) while metal defaults to non-null Rust `String` unless `-D rust_string_nullable` is explicitly enabled.
  Treat cross-mode string work as compatibility-sensitive: map key types, `toString` trait bridges, hardcoded `String` paths, and runtime/native API signatures must be checked in both contracts.
  - Concrete breakage pattern: generated code can expect `HxString` while runtime/native APIs still take raw `String`
    (for example `hxrt::array::Array::join`, `sys.io.*.writeString/readLine`, `std::process::Command` args), producing large `E0308` type-mismatch cascades.
  - Interop guardrail: runtime APIs that conceptually accept string separators/paths/labels should prefer flexible signatures (`AsRef<str>`/`&str`) so both `String` and `hxrt::string::HxString` work without callsite churn.
    - Current concrete fix: `hxrt::array::Array::join` is generic over `AsRef<str>` and `HxString` implements `AsRef<str>`.
- Dynamic args: when calling a function expecting `Dynamic` (e.g. `Sys.println(v:Dynamic)`), the compiler boxes non-`Dynamic` args via `hxrt::dynamic::from(...)` and clones non-`Copy` inputs to avoid Rust moves.
- Nullable locals: when a `Null<T>` local is initialized to `null` and the **very next statement** assigns it, codegen elides the initial `None` to avoid Rust `unused_assignments` / `unused_mut` warnings (see `test/snapshot/null_optional_args`).
- Extern bindings: for `extern class` types, `@:native("some::rust::path")` maps the class to a Rust path, and `@:native("fn_name")` maps fields/methods.
  - Gotcha: Haxe may rewrite names and store the original in `:realPath`; for extern fields, prefer the post-metadata identifier (`cf.name`) unless `@:native(...)` overrides it.
- `haxe.io.Bytes` override is `extern` to prevent stdlib inlining; keep its Rust mapping (`HxRef<hxrt::bytes::Bytes>`) as a special-case that must win over generic extern-path mapping.
- Properties vs storage:
  - Only **physical** vars are emitted as Rust struct fields. Non-storage properties (`get/set`, `get/never`, etc.) are lowered to accessor calls.
  - Property assignments must return the setter return value (Haxe semantics), not necessarily the raw RHS.
  - Storage-backed accessors (`default,get` / `default,set`) commonly use `return x = v;` in Haxe; codegen must treat `x` inside `get_x`/`set_x` as direct backing-field access to avoid recursive calls.
  Haxe itself turns every use of a property into a `get_x()` / `set_x(v)` call. A typed field read or assignment that
  is left on a stored property (`var x(default, set) = 1`, `@:bypassAccessor`) means the stored value, so lowering
  never calls the accessor for it (haxe_rust-juf2).
  - In inherited method shims, the typed AST may type `this` as the base class; for property/field lowering, treat `this` as `currentClassType` (the concrete class being compiled) to avoid calling base methods with `&RefCell<Sub>` receivers.
- Profiles:
  - Default is portable output.
  - Supported selector values are `-D reflaxe_rust_profile=portable|metal` (no aliases).
  - Profile names are semantic contracts, not output-quality labels:
    - `portable` means Haxe-portable semantics first. Treat it as the default product path, not a slow/safe lane.
    - `metal` means explicit Rust-native authoring semantics, stricter boundaries, and optional reduced/no-HXRT runtime.
    - `idiomatic` is **not** a profile selector. Treat idiomatic Rust output as a quality goal for every profile.
      Portable output should be idiomatic when Haxe semantics permit; metal output should be idiomatic while honoring its Rust-first contract.
  - Architecture slogan: portable by default, Rust-native by opt-in, metal-like performance whenever the compiler can prove Haxe semantics are preserved.
    The optimizer/planner may lower portable abstractions into native Rust representations, but must not silently change the source contract or hide metal fallback where a user explicitly selected `metal`.
    Runtime/tool consumers may choose `metal` first when they need Rust-native behavior, strict host boundaries, or production performance now.
    Treat those cases as pressure to improve generic portable-to-metal convergence where semantics allow, not as permission for project-specific compiler shortcuts.
  - Portable native-import policy: importing native target modules from portable app code emits warnings by default and is recorded in `contract_report.*`.
    `nativeImportHits` preserves the source-text import diagnostic signal; `nativeImportHitsTyped` records user-source typed module usage so aliases and fully-qualified target-native references are visible in deterministic reports.
    Use `-D rust_portable_native_import_strict` to escalate those warnings to errors.
  - Metal policy: `reflaxe_rust_profile=metal` auto-enables strict app-boundary mode (`reflaxe_rust_strict`) so raw app-side `__rust__` is rejected by default.
    Typed framework facades in `src/reflaxe/rust/macros` and `std/rust/metal` remain allowed.
  - Metal string contract: in default non-null string mode, `String` cannot be assigned `null`.
    Use `Null<String>` for nullable values; explicit `== null` / `!= null` checks on strict non-null `String` lower to constant `false` / `true`.
  - Minimal-runtime policy: today, `-D rust_no_hxrt` is metal-only and must remain a hard contract.
    In that mode, do not rely on Cargo-link failures as enforcement; run source/typed-AST no-hxrt eligibility first so Dynamic/reflection/anonymous-runtime/platform blockers fail with stable `runtimeRequirements` reason kinds, then keep the emitted-code no-runtime guard pass (`NoHxrtPass`) active so remaining generated `hxrt` references fail with actionable module-level diagnostics.
    Future capability-driven portable no-hxrt support requires positive portable-facade eligibility fixtures before this policy can be widened.
  - Metal diagnostics gotcha: aggregate `ERaw` fallback diagnostics once per compile (with top modules) instead of warning per transformed module; this keeps fallback signals actionable in large std-heavy builds.
  - Optional formatter hook: `-D rustfmt` runs `cargo fmt --manifest-path <out>/Cargo.toml` after output generation (best-effort, warns on failure).
- TUI testing: prefer ratatui `TestBackend` via `TuiDemo.renderToString(...)` and assert in `cargo test` (see `docs/tui.md` and `examples/tui_todo/native/tui_tests.rs`).
  - Non-TTY gotcha: `TuiDemo.enter()` must never `unwrap()` terminal initialization. If interactive init fails (or stdin/stdout aren’t TTY), it must fall back to headless so `cargo run` in CI doesn’t panic.
  - Rust test harness gotcha: when using a shared `Mutex` in tests, recover poisoned locks with `lock().unwrap_or_else(|e| e.into_inner())` so one failing assertion does not cascade into unrelated `PoisonError` failures.
  - Path privacy gotcha: cleanup/util scripts should log repository-relative paths (not machine-absolute paths) to avoid leaking local filesystem details in terminal/CI logs.
  - Harness linkage gotcha: keep `Harness.__link()` reachable in all compile variants (not only `tui_headless`) so Rust tests that call `crate::harness::*` compile in both dev and CI outputs.
- `@:coreApi` gotcha: core types must match upstream public API exactly. Any extra helpers must be private.
  - Use `@:allow(...)`/`@:access(...)` to make private helpers usable by sibling std types.
  - Backend rule: private members in an `@:allow/@:access` class are emitted as `pub(crate)` in Rust so cross-module calls compile.
- Threading (sys.thread): the current `HxRef<T>` implementation uses `Arc<...>` + locking so admitted
  payloads can cross OS threads when their owning API and generated bounds permit it; the opaque
  handle name is not blanket `Send + Sync` authority for arbitrary native values.
  - `sys.thread.Thread` + core primitives exist; `sys.thread.EventLoop` is runtime-backed. See `docs/threading.md`.

## Testing + CI

- Behavior-first testing rule: before adding broad permutations for meaningful new or changed behavior,
  write down the concrete preconditions/input, compile or runtime action, observable result, important
  error/edge behavior, owning product surface, and exact claim being protected. Beads acceptance criteria,
  a small fixture table, or Given/When/Then prose are all acceptable; do not add a Gherkin framework for
  this bookkeeping alone.
- Red-state rule: use the smallest test that can faithfully observe the behavior, run it before the fix,
  and record the exact command plus the relevant failure reason in the Bead, PR, or durable audit note.
  A separate failing commit is optional. After the focused test passes, run the next real boundary owner
  (normally generated Rust plus Cargo and runtime) and then the appropriate broader ring.
- Expected-result rule: state where the expected answer comes from: the Haxe/Rust contract, a manually
  written minimal expectation, pinned comparison implementation, invariant, reviewed generated file, or
  real consumer behavior. Never generate an expected answer with the emitter under test or copy its
  decision algorithm into the test.
- Tracer-bullet rule: a new representation, ABI, runtime, package, or platform capability begins with one
  narrow authored-Haxe path through compiler generation, strict target build, and the real observable
  result before a permutation matrix is added. Keep both the focused regression and the representative
  real-boundary proof when they protect different failure modes.
- Keep these product surfaces independent: portable compiler behavior; representation/ownership/metal;
  runtime-backed behavior; no-hxrt; diagnostics/source maps; and Cargo/package/downstream/platform.
  Official Haxe target qualification applies only to the portable compiler surface. A green result in one
  surface must not be used to advance another surface's claim.
- `docs/testing-surface-scorecards.json` owns the checked surface, feedback-ring, example-tier, and
  representative-workflow inventory. Run `npm run docs:sync:testing-scorecards` after reviewing that
  structured source, then `npm run test:testing-surface-scorecards`. Do not hand-edit the generated
  `docs/testing-surface-scorecards.md`.
- Portfolio ranges are review prompts, not quotas: evaluate focused owners, real Haxe-to-Rust-to-Cargo
  integration, and downstream/platform checks separately per surface. Do not count static formatting,
  lint, schema, freshness, workflow, or security guards as behavior owners, and do not add test volume
  merely to improve a percentage.
- High-risk changes to representation, runtime, ABI, packages, security, migration, exact locations, or
  public claims require a review pass distinct from implementation. Challenge whether the test would fail
  under the bug, whether its expected answer is independent, whether negative cases or real boundaries are
  missing, whether a selector could skip the owner, and whether the claim is broader than what ran.
- CI health is a hard prerequisite for downstream consumer work such as the codex-hxrust sibling checkout. If CI is reported or observed failing, stop downstream feature work, inspect the failing run, fix the compiler/runtime/tests here first, commit and push the fix, and verify CI is passing or record an explicit equivalent green validation before resuming downstream work.
- Run snapshots locally: `bash test/run-snapshots.sh`
- Run upstream stdlib sweep locally:
  - Tier1 (default): `bash test/run-upstream-stdlib-sweep.sh` (or single-module: `--module haxe.Json`)
  - Tier2 (broader): `bash test/run-upstream-stdlib-sweep.sh --tier tier2`
- Run standard-library boundary and source-record guards locally:
  - `npm run stdlib:audit:candidates`
  - `npm run stdlib:sync:tier2`
  - `npm run stdlib:sync:allowlist`
  - `npm run guard:upstream-stdlib-boundary`
  - `npm run guard:stdlib-ledger`
  - `npm run guard:portable-stdlib-allowlist`
  - `npm run guard:stdlib-candidates`
  - `npm run guard:stdlib-candidate-gap` (defaults to strict zero-gap; override only intentionally via `PORTABLE_STDLIB_CANDIDATE_GAP_MAX`)
  - `guard:stdlib-ledger` also enforces that every module marked importable in
    `docs/stdlib-provenance-ledger.json` is represented in Tier2; intentional non-importable boundary
    modules must carry `tier2SweepExcludeReason` in that file.
- Run Windows-safe smoke subset locally: `bash scripts/ci/windows-smoke.sh` (same subset used by the Windows CI job).
- Run packaged-install smoke locally: `bash scripts/ci/package-smoke.sh` (build zip, install into local haxelib repo, compile, cargo build).
  - Regression coverage includes a symlinked working-directory compile pass to catch path-alias mismatches when classifying framework std files.
- Run HXRT overhead benchmarks locally: `bash scripts/ci/perf-hxrt-overhead.sh`
  - Refresh baseline intentionally: `bash scripts/ci/perf-hxrt-overhead.sh --update-baseline`
  - Perf harness gotcha: metal benchmark cases use `-D rust_metal_allow_fallback` by design so trend tracking remains available while metal-clean lowering is still in progress.
    Keep the dedicated `hot_loop_no_hxrt` case strict (`-D rust_no_hxrt` without fallback) as the no-runtime parity signal.
- Run metal fallback-count guard locally: `bash scripts/ci/check-metal-fallback-counts.sh`
  - Refresh fallback baseline intentionally: `bash scripts/ci/check-metal-fallback-counts.sh --update-baseline`
  - Metal policy timing: `scripts/ci/check-metal-policy.sh` prints per-case timings and a summary.
    If this stage is slow, inspect repeated optional-fallback checks first; prefer consolidating multiple forbidden-regex assertions for the same fixture/HXML before adding parallelism.
- Update a snapshot’s golden output (after review): `bash test/run-snapshots.sh --case <name> --update`
- Run the full CI-style harness locally (snapshots + all examples): `npm run test:all` (alias for `bash scripts/ci/harness.sh`)
  - Change-gate rule: for any non-trivial compiler/runtime/std/example code change, run the full harness (`npm run check:harness`)
    before marking work complete (unless explicitly scoped to docs-only or user-approved partial validation).
  - Convenience command: `npm run hooks:check:full` runs lint/docs guards plus the full harness.
  - Harness cleanup policy: by default, `scripts/ci/harness.sh` and `scripts/ci/windows-smoke.sh` clean generated `out*` folders and `.cache/*target*` on exit.
    - Keep artifacts intentionally for debugging with `KEEP_ARTIFACTS=1`.
    - Manual cleanup: `npm run clean:artifacts` (outputs only) and `npm run clean:artifacts:all` (outputs + caches).
  - Harness snapshot parallelism: `scripts/ci/harness.sh` runs snapshot cases in bounded parallel batches by default (`HARNESS_SNAPSHOT_JOBS=4`).
    Use `HARNESS_SNAPSHOT_JOBS=1` to force the old serial path; direct `test/run-snapshots.sh` runs remain serial for focused debugging.
    GitHub CI intentionally overrides this to `HARNESS_SNAPSHOT_JOBS=6`; keep the script default more conservative for local machines.
  - Harness package-smoke skip: GitHub CI runs `scripts/ci/package-smoke.sh` as a dedicated step before the full harness, then sets
    `HARNESS_SKIP_PACKAGE_SMOKE=1` for `scripts/ci/harness.sh` to avoid the duplicate package-smoke stage.
    Do not set this flag locally unless package smoke already ran in the same validation flow.
  - Harness stage selector: `HARNESS_STAGES` accepts `all` (default) or comma/space-separated groups:
    `snapshots`, `conformance`, `policy`, `packaging`, `examples`, `parity`.
    Unknown stage names fail fast; keep local `npm run test:all` on the default full suite unless intentionally validating a focused CI shard.
  - CI harness split: GitHub Actions runs harness shards in parallel and keeps `Snapshots + Examples` as the aggregate gate.
    If adding/removing a harness shard, update both the shard job and the aggregate `needs`/result check so a missing shard cannot silently pass.
  - Example CI reuse: `scripts/ci/harness.sh` may reuse a previously compiled developer/example HXML for a CI run variant only when the
    normalized HXML contents match exactly after removing `-D rust_output=...`.
    Keep CI-specific semantic flags (`*_headless`, explicit profiles, native-mode defines, etc.) distinct so those variants still compile separately.
    The harness runs snapshot clippy as a separate curated serial pass so `--case` does not accidentally clippy every snapshot.
- Install the repo pre-commit hook (gitleaks + guards + Beads integration): run `npm run hooks:install`
  (requires `gitleaks` installed). The installer delegates the marked Beads section to
  `bd hooks install --chain` when the checkout has a Beads workspace.
- Canonical gitleaks entrypoint: use `scripts/security/run-gitleaks.sh` (`npm run security:gitleaks`, `npm run security:gitleaks:staged`).
  Keep pre-commit + CI wired to this shared script to avoid drift in flags/version behavior.
- Local-path leak policy: run `scripts/lint/local_path_guard_staged.sh` in pre-commit and `scripts/lint/local_path_guard_repo.sh`
  in repo-wide guard checks/CI to prevent machine-local paths from entering tracked files.
- Dynamic policy guard: `scripts/lint/dynamic_usage_guard.sh` is part of hooks/CI and fails on any non-allowlisted `Dynamic` mention in first-party `*.hx`/`*.cross.hx` files.
  Keep intentional compatibility/runtime boundaries in `scripts/lint/dynamic_allowlist.txt` and remove avoidable `Dynamic` elsewhere.
  - Scan model: the guard is comment-aware; comment-only/doc-text mentions are ignored so the allowlist tracks code boundaries, not prose churn.
  - Exact-line allowlist gotcha: edits above an approved boundary can move its `path:line` entry even
    when the boundary itself is unchanged. After moving compiler code, run the guard, compare every
    reported line with the documented boundary, and update only the verified line entries; never
    widen an entry to the whole file just to avoid future line-number maintenance.
  - Compiler boundary-literal pattern: keep the unavoidable Haxe dynamic type-name literal centralized in
    `RustCompiler.dynamicBoundaryTypeName()` and route lookups/comparisons through it to prevent scattered allowlist churn.
  - Allowlist strictness: file-scoped entries must include an inline `# FILE_SCOPE_JUSTIFICATION: ...` comment in
    `scripts/lint/dynamic_allowlist.txt`; otherwise the guard fails during parsing.
- Deprecated-define guard: `scripts/lint/deprecated_define_guard.sh` is part of hooks/CI and fails if removed selectors/defines
  (`reflaxe_rust_profile=idiomatic|rusty`, `rust_async_preview`, `rust_profile_contract_report`, `rust_hxrt_plan_report`)
  reappear outside explicit migration/negative-test allowlisted files.
  It also fails on stale naming artifacts (`idiomatic_profile`, `async_preview_retry`, `profile_contract.*`, `hxrt_plan.*`)
  to enforce hard-cutover naming.
- Runtime gotcha: snapshots embed `runtime/hxrt/**` into `test/snapshot/**/intended/hxrt/`, so any change under `runtime/hxrt/` requires `bash test/run-snapshots.sh --update` to keep goldens in sync.
- Portable string gotcha: `hxrt::string::HxString` is shared immutable text (`Option<Arc<str>>`), so a
  clone is a reference-count increment. Build one from a `&str` directly (`HxString::from(slice)`);
  `HxString::from(slice.to_string())` copies the text twice. Converting an owned `String` copies once.
  Measure string changes with the `strings` perf case (`test/perf/strings`, per-case by name).
- Text position gotcha (haxe_rust-u4lg): `HxString` knows where the characters of a long text are, and a
  `&str` does not. A runtime function that reads text by character position takes `HaxeText`, and generated
  code passes the string itself (`positionedText`), never `s.as_str()`; otherwise `while (i < s.length)
  s.charCodeAt(i++)` takes quadratic time. Metal's Rust `String` still walks from the start.
- Pair-loop gotcha (haxe_rust-ytik, haxe_rust-82c4): `ArrayPairLoop` turns `for (index => item in array)` into
  a counting loop before analysis and lowering, reusing the ids of Haxe's two generated locals. Lowering
  writes a Rust `for` only when the counter starts at 0, steps by 1, reads exactly `a[i]` and is not used
  again. Decide every refusal before compiling any part, because the `while` form compiles the same parts
  again. `RFor` holds a pattern, so passes ask `RustPathAnalysis.patternBindsName`, not a name.
- Text-accumulator gotcha (haxe_rust-ynlj): a portable `var s = "literal"` or `var b = new StringBuf()`
  whose following statements only append (`s += x`, `b.add/addChar/addSub`, in statement position,
  values not mentioning the local, no closure mention) is a local Rust `String` grown with `push_str`
  and converted once where the text is first read (`TextAccumulatorAnalyzer`). Choose each appended
  value's text exactly as the general concatenation does (String as itself, else
  `stringifyThroughDynamic`), so saved Dynamic decisions stay used; a String `b.add(x)` retires its
  saved crossing because nothing is boxed. A null or non-literal start value keeps the general path:
  a region whose appends never run must still read `null`. Metal's Rust `String` locals append in place
  anywhere outside a captured cell. An escaping StringBuf still rebuilds its field per append.
- Source-map freshness gotcha: `rust-source-map.json` describes the compiler-emitted UTF-8 bytes and
  is guarded by the complete generated filename, byte length, and SHA-256. `cargo fmt`, `-D rustfmt`,
  or a manual `.rs` edit intentionally makes exact lookup fail. Never repair this by basename/line
  guessing; consume diagnostics before formatting or regenerate the crate.
  Hash the same `haxe.io.Bytes` used for offsets with `Sha256.make(bytes).toHex()`; the string
  convenience hash is not a byte-contract substitute and diverges from standard UTF-8 SHA-256 for
  non-ASCII generated source on the macro target.
- Source-map origin-transfer gotcha: origin wrappers are semantically invisible but still own the
  bytes they wrap. Structural recognizers must peel and rebuild complete `EOrigin`/block-tail chains;
  destructive rewrites must move statement/expression origins onto the surviving node; and an enum
  whole-value alias must never replace the complete arm block or erase live payload bindings.
  `rust-source-map-policy.json` is the single source for compiler-generated reason IDs; run
  `npm run docs:sync:rust-source-map-policy` instead of editing the Haxe enum or schema list by hand.
- Snapshot runner gotcha: many snapshot crates share the same crate name (`hx_app`), so `test/run-snapshots.sh` must isolate `CARGO_TARGET_DIR` per case/variant
  (using a shared base cache) to avoid binary collisions and incorrect `stdout.txt` comparisons.
- `cargo hx` wrapper gotcha: when a smoke/test run compiles both the repo wrapper tool (`tools/hx`) and generated-template wrappers with a shared `CARGO_TARGET_DIR`,
  Cargo can reuse a binary compiled with the wrong `CARGO_MANIFEST_DIR` and resolve `scripts/dev/cargo-hx.sh` to the template copy.
  Keep wrapper-target dirs isolated for mixed-root/template checks (see `scripts/ci/template-smoke.sh`).
- Docs tracker gotcha: for progress-doc drift checks, compare docs before/after `npm run docs:sync:progress` (not against git HEAD) so checks work in dirty worktrees too.
- Docs tracker source-of-truth gotcha: generated tracker docs must derive readiness/baseline status from explicit milestone/gate issues,
  not from umbrella roadmap epics. Umbrella epics stay open for planning and will make generated status falsely read as `open`.
- Docs tracker guard policy: `npm run docs:check:progress` must fail on stale tracker-backed docs even when `bd` is unavailable (fallback source is `.beads/issues.jsonl`, so keep tracker status commits synced via `bd sync`).
- Semantic-confidence gotcha: `scripts/ci/generate-semantic-confidence-summary.js` discovers cases with `git ls-files`, so plain `npm run docs:check:evidence`
  can report stale counts in a dirty worktree where new snapshot directories are still untracked.
  For intended-stack validation before staging, use a temporary full index (`GIT_INDEX_FILE=... git add -A`) and run `npm run docs:check:evidence` under that index.
  Once cases are staged, the repo pre-commit hook requires both generated summary artifacts to be staged, free of unstaged edits, and byte-for-byte current.
- Comparison-program gotcha: `test/run-semantic-diff.py` compiles both programs with `-D no-traces`, so a
  program that prints with `trace` compares nothing. Print with `Sys.println`. The runner fails a program
  that prints nothing.
- Array-field gotcha (haxe_rust-sckw): `items.length`, `items[i]` and similar operations on a field run
  inside the field's borrow (`lower/BorrowedArrayField`) instead of copying the array handle. Only add an
  operation there that runs no Haxe code, and never admit an argument that can take a lock.
- Directly stored array gotcha (haxe_rust-bx11): a private array that no other code can reach is a plain `Vec` in
  the object struct (`analyze/PrivateArrayFieldAnalyzer`, `lower/DirectArrayField`). Ask `isDirectArrayField`
  before you emit the type, a default value or a read of an array field. A read of the whole array has no Rust
  form and stops with an internal compiler error, so a new use must first be admitted by the analyzer. Every
  question about the rest of the program must be one that `FactReadLog` records.
  The object of such a use must be `this` or a local that nothing assigns again: the index and the value run before
  the object is opened, so `o.items.push({ o = other; 7; })` would change the wrong object. A second name
  (`var a = items`) keeps the array direct only when it has exactly the field's type.
- Null inside an abstract gotcha (haxe_rust-ofsa): `abstract Maybe(Null<Int>)` is its `Null<Int>` at run time. Ask
  `RepresentationTypeAnalyzer.nullInnerType` or `unwrapAliasesAndNull` whether a type holds null, never the outer type
  name. `abstractOverNull` remembers its negative answers for one request, and `beginRequest` clears them.
  In an inherited method, `T` means the type that the child gives it (`specializeCurrentMethodType`).
- Nullable type argument rule (haxe_rust-s2r6): `Cell<Null<Int>>` and `Cell<Int>` are one Haxe type and two Rust types.
  An object cannot be converted, so the compiler stops with `HXRS-NULLABLE-TYPE-ARGUMENT` at the Haxe line. Haxe
  often adds the `Null` itself: `new Cell(() -> Std.parseInt(text))`.
- Untyped array fact gotcha: arrays of plain values are always readable as untyped arrays. For other elements the
  compiler adds the access table only when the program reads an untyped array somewhere (`UNTYPED_ARRAY` in
  `RustCompiler`). A new way to read or ask about an untyped array must set that fact, or it silently answers
  "not an array". Test it in a program that has no other untyped array use.
- Assignment statement rule: `lower/DiscardedAssignment` removes the copy that an assignment keeps for its value when
  the assignment is only a statement. It keeps the `__tmp` name when the value may hold a read guard, because that
  guard would block the write.
- First field values (haxe_rust-ubw7): leading `this.field = value` assignments become the struct literal, also those of
  parent constructors, which run at their `super(...)` call. The analysis and the lowering both ask
  `analyze/ConstructorStart`; change the rule only there. A constructor argument that a later first value still reads is
  cloned, not moved. Compile each value once.
- Whose `T`? In the child's copy of an inherited method, `T` of the parent means the child's type, but a constructor or
  method that this code calls declares a `T` of its own, even when both belong to the same class (`new Pair(b, a)` inside
  `Pair.flip`). Ask `openParameter(declared)` for the callee's signature, and `specializeCurrentMethodType` or
  `withChildType` for values of the code that is compiled now (haxe_rust-8yii, haxe_rust-h26m, haxe_rust-zs8l).
- Nullable values through a generic parent (haxe_rust-x10s): the trait of `Pair<A, B>` declares `A`, where a child of
  `Pair<Null<K>, K>` has an `Option<K>`. Convert with `implementedTraitSlot` or `nullableParentSlot`, whose answer is null
  when both sides already have the same Rust type.
- Null in enums (`analyze/EnumNullPolicy`): in portable, an enum that receives null gets the hidden variant `__HxNull`.
  Test for it with `matches!`, because the enum need not have equality. `enumNullValue(type)` is null for every other
  enum and in metal.
- Object identity in generic code (haxe_rust-vrmx): `GenericNeed.Identity` is the bound `HxRefLike` of `ObjectMap` keys.
  It comes from the `@:rustGeneric` bound of the used function. Do not state bounds on a std class that has
  `@:rustInferBounds`: callers with their own type parameter do not see them.
- Start of a program (haxe_rust-1vv1): Haxe computes static variables and runs each `static function __init__()`
  before `main`, in the order of `Context.getAllModuleTypes()`. `StaticStart.runsAtStart` decides which static cells
  `main` fills first; every other cell stays lazy. `TypedClassExecutableFields` shows `__init__` as an ordinary static
  method, because Haxe keeps it apart in `ClassType.init`. A new pass over methods must use its `statics` or
  `collect`, not `classType.statics.get()`, or it misses that code.
- Changes to typed bodies: analysis and lowering each read their own copy of a body. A rewrite that both must see
  (`LateLocals`, `ArrayPairLoop`, casts to an expected type argument) belongs in `ExpectedTypeArguments.applyInFunction`,
  and must find nothing to do the second time. A rewrite in lowering alone leaves saved decisions unused.
- Expected function signatures: a call path that compiles its own arguments must use `compileExprWithExpectedFunction`
  with the parameter's applied type. With plain `compileExpr`, `log.add(() -> 3)` for `Log<Void->Dynamic>` builds an
  `Int` function and the saved conversion of its result stays unused (haxe_rust-8cea).
- Maps with an open key: `Map<K, V>` is the shared `IMap` form in generic code and a map class where `K` is known.
  Every place that passes a value between the two needs `openMapInterface` for the type and `castToKnownMap` for the
  value, and the map class must be registered in `scanEmittedBodiesForDynamicUse` (`addObjectTarget`), or the cast throws.
- Null access: generated code throws through `hxrt::exception::null_access()` (`nullAccess()` in the compiler). Do not
  write the boxed text at each place.
- Late text interpolation gotcha: Haxe 4 parses the expression in `'${...}'` from a text as long as the file up to that
  place. In a large compiler file each one costs time and memory, so join texts with `+` there
  (`npm run guard:late-interpolation`).
- Array-loop gotcha: a Haxe `for (x in items)` checks the length for each element. Code that the loop calls can
  change the array, so never fix the length or copy the elements when a loop starts.
- Snapshot-selection gotcha: `test/run-snapshots.sh --case NAME` must fail when no runnable case matches.
  A successful empty selection is not validation evidence. Keep the stub-tool regression in
  `test/scripts/ci-harness-workflow.test.js` covering missing arguments, empty suites, and default/variant cases.
- Disk-space gotcha: full snapshot regeneration and full harness runs can consume many GB in `test/snapshot/**/out*`, `examples/**/out*`, Cargo caches/registries, and `.cache/examples-target`.
  The independent consumer checkout's generated Cargo `target` directories can also retain tens of GB across
  QA runs; they are rebuildable Cargo artifacts, but this repository's cleanup script cannot own a
  sibling checkout. If you hit `No space left on device`, clean this repository with
  `npm run clean:artifacts:all`, remove only stale consumer `target` directories when that checkout is
  in scope, verify free space, and then rerun the failed gate. Never record an ENOSPC harness stop as
  a compiler failure.
  When adding a new harness stage that writes ignored generated outputs or Cargo target/cache roots,
  update `scripts/ci/clean-artifacts.sh` in the same change so `npm run clean:artifacts:all`
  actually restores the repo to a no-generated-artifacts state after full validation.
- Prefer DRY snapshot cases: use multiple `compile.<variant>.hxml` files in the same `test/snapshot/<case>/`
  directory (and `#if <define>` shims when needed) rather than duplicating snapshot directories for each profile.
  - Convention: `compile.hxml` → `out/` + `intended/`; `compile.metal.hxml` → `out_metal/` + `intended_metal/`.
- Pre-push directive: keep `main` green by running the closest local equivalent of CI before `git push`:
  - `npm ci --ignore-scripts --no-audit --no-fund`
  - `bash test/run-snapshots.sh --clippy` (runs curated clippy checks on a small subset of snapshot crates)
  - `bash test/run-upstream-stdlib-sweep.sh` (Tier1 curated upstream std imports under `-D rust_emit_upstream_std`)
  - `bash test/run-upstream-stdlib-sweep.sh --tier tier2` (blocking CI gate for broader parity coverage)
  - `bash scripts/ci/perf-hxrt-overhead.sh` (soft-budget warnings + artifact report)
  - `cargo fmt && cargo clippy -- -D warnings`
  - Smoke-run any examples you touched (e.g. `(cd examples/tui_todo && haxe compile.hxml && (cd out && cargo run -q))`)
- CI runs:
  - `test/run-snapshots.sh` (runs `cargo fmt` + `cargo build -q` per snapshot)
  - Keep `scripts/ci/check-metal-policy.sh` regex expectations in sync with emitted contract diagnostics and wire every `test/negative/metal_*` fixture into that script so metal subset enforcement cannot silently drift.
  - `test/run-upstream-stdlib-sweep.sh` (Tier1 per-module actionable compile/fmt/check for upstream std modules)
  - `test/run-upstream-stdlib-sweep.sh --tier tier2` (blocking CI gate for broader parity coverage)
  - `guard:stdlib-candidates` (parity-gap check; weekly + main CI upload `portable-stdlib-candidates` artifact)
  - `guard:stdlib-candidate-gap` (weekly hard budget check; keep default budget at 0 unless an approved transition explicitly sets an override)
  - `scripts/ci/package-smoke.sh` validates the packaged artifact via isolated local `haxelib` install + Rust build (including symlink-cwd alias regression).
  - `scripts/ci/perf-hxrt-overhead.sh` benchmarks HXRT overhead (`hello`/`array`/`hot_loop`/`hot_loop_inproc`/`hot_loop_no_hxrt`/`bytes`/`json`/`json_schema_validate`/`int64`/`particles`/`strings` vs pure Rust baselines + chat profile spread) and emits soft-budget warnings + artifacts.
  - `scripts/ci/template-smoke.sh` scaffolds `templates/basic` via `scripts/dev/new-project.sh` and executes the full task-HXML matrix (`compile.build`, `compile`, `compile.run`, `compile.release`, `compile.release.run`).
  - CI shell-tooling compatibility: scripts must not hard-require `rg`; always keep a `grep`/`find` fallback.
    - Fallback test knob: set `REFLAXE_NO_RG=1` to force non-`rg` paths during local validation.
    - Local zsh wrapper gotcha: do not store command exit codes in a variable named `status`;
      zsh exposes `$status` as read-only, so use `hook_status`, `exit_code`, or similar instead.
  - `scripts/ci/harness.sh` runs snapshots, conformance checks, metal boundary policy, fallback/idiom count guards, upstream stdlib sweep, package smoke, template smoke, then compiles all non-CI example variants (`compile*.hxml`, excluding `*.ci.hxml`) and runs every CI variant present (`compile*.ci.hxml`, fallback `compile.hxml` when no CI file exists), including `cargo test` + `cargo run`.
  - `scripts/ci/windows-smoke.sh` runs on `windows-latest` and validates a Windows-safe subset (fmt/clippy + `hello_trace`/`sys_io` snapshots + `examples/sys_file_io` + `examples/sys_net_loopback`).
  - Weekly CI evidence summary steps are `if: always()` and must tolerate missing evidence artifacts when an earlier harness stage fails before generating them.
    Avoid escaped `\n` heredocs inside shell command substitutions in workflow YAML; use a normal literal-block heredoc or script file so GitHub's generated shell is valid Bash.
    For long Cargo-heavy weekly jobs, keep Cargo network retries enabled and disable HTTP multiplexing in CI to reduce transient crates.io HTTP2 failures.

## Build (native)

- Default: compiling with `-D rust_output=...` generates Rust and runs `cargo build` (debug) best-effort.
- HXML default policy: new user-facing `compile*.hxml` files should compile+run by default via `-D rust_cargo_subcommand=run`
  (and usually `-D rust_cargo_quiet`), unless the file is explicitly CI/headless/build-only scoped.
- The generated Cargo crate emits a minimal `.gitignore` by default (opt-out: `-D rust_no_gitignore`).
- Codegen-only: add `-D rust_no_build` (alias: `-D rust_codegen_only`).
- Deny warnings (opt-in): add `-D rust_deny_warnings` to emit `#![deny(warnings)]` in the generated crate root.
- Forbid unsafe Rust (opt-in): add `-D rust_forbid_unsafe` to emit `#![forbid(unsafe_code)]` in the generated crate root.
- Release: add `-D rust_build_release` / `-D rust_release`.
- Optional target triple: `-D rust_target=x86_64-unknown-linux-gnu` (passed to `cargo build --target ...`).
- Cargo/tooling knobs (for parity with other targets’ tool scaffolding):
  - `-D rust_cargo_subcommand=build|check|test|clippy|run` (default: `build`)
  - `-D rust_cargo_features=feat1,feat2`
  - `-D rust_cargo_no_default_features`, `-D rust_cargo_all_features`
  - `-D rust_cargo_locked`, `-D rust_cargo_offline`, `-D rust_cargo_quiet`
  - `-D rust_cargo_jobs=8`
  - `-D rust_cargo_target_dir=...` (sets `CARGO_TARGET_DIR`)

## Tooling (lix)

- This repo uses **lix** for a pinned Haxe toolchain (see `.haxerc`).
- `haxe_libraries/reflaxe.rust.hxml` is a self-referential config so `-lib reflaxe.rust` works in `test/**` and `examples/**` without `haxelib dev`.
- `test/run-snapshots.sh` prefers the project-local Haxe binary at `node_modules/.bin/haxe` when available (override with `HAXE_BIN=...`).
- Dev watcher policy: `scripts/dev/watch-haxe-rust.sh` owns a session-local Haxe compile server in watch mode (`haxe --wait` + `--connect`) for fast incremental rebuilds.
  - Keep server ownership scoped to the watcher session (avoid attaching to external long-lived servers by default).
  - `--once` intentionally compiles directly by default.
  - Disable server mode explicitly with `--no-haxe-server` or `HAXE_RUST_WATCH_NO_SERVER=1` when debugging cache-related behavior.
  - Watch-mode cargo gotcha: normalize compile phase by mode (`run/test` force `-D rust_no_build`, `build` forces `rust_cargo_subcommand=build`) so task-style `.hxml` defaults (for example `rust_cargo_subcommand=run`) do not cause duplicate cargo invocations.
- Cargo task driver: use `cargo hx ...` (alias for `scripts/dev/cargo-hx.sh`) as a project-local runner (`compile -> cargo action`) instead of proliferating task-specific `compile.*.hxml` files.
  - Convenience aliasing: `examples/.cargo/config.toml` keeps `cargo hx ...` working from inside any `examples/<name>/` directory without extra flags.
  - Template parity: generated projects from `scripts/dev/new-project.sh` must include a local `cargo hx` alias/driver too (`templates/basic/.cargo/config.toml` + `templates/basic/scripts/dev/cargo-hx.sh`).

## Releases

- GitHub Actions:
  - `.github/workflows/ci.yml` runs on PRs/pushes to `main`.
  - The normal `release` job is the final job in `.github/workflows/ci.yml`, runs only for a push to
    `main`, depends on the required jobs from that same run, checks out `github.sha`, and alone gets
    `contents: write`.
  - `.github/workflows/release-repair.yml` is manual existing-tag repair only. It must never derive a
    version, create/move/delete a tag, or fall back from the supplied tag to `main`.
  - `.github/workflows/rustsec.yml` runs `cargo audit` on a schedule.
  - Workspace gotcha: exclude `examples/` + `test/` + `.cache/` from the root workspace so `cargo fmt/build` works inside generated `*/out/` crates during snapshot and template-smoke runs.
- Packaging policy: `scripts/release/package-haxelib.sh` delegates the generic layout work to the vendored Reflaxe `Run build` flow, which merges `reflaxe.stdPaths` into `classPath`, converts `_std/*.hx` sources into packaged `*.cross.hx`, and sanitizes `haxelib.json` (remove `reflaxe` field). The script still ships target-required `runtime/` + `vendor/`.
- Release toolchain gotcha: the CI `release` job and repair workflow must install the pinned lix Haxe
  toolchain before packaging. The local artifact plugin executes `scripts/release/package-haxelib.sh`,
  which runs Reflaxe build through `haxe`/`haxelib`.
  Keep this setup aligned with the CI package-smoke Haxe setup; `npm ci --ignore-scripts` alone is insufficient because it skips lix postinstall and can leave `haxelib` without its Neko runtime.
- Conventional commits are required on `main` so semantic-release can compute the next version.
  - Use `feat:` for minor and `fix:` for patch. On ungraduated `0.x`, `feat!:` /
    `BREAKING CHANGE:` deliberately advances the minor line; after stable approval it advances the
    major line normally.
  - GitHub Release notes are the canonical changelog. The locked release-notes generator must be
    exercised through `test:release-notes` with feat/fix/perf, scoped, bang-header, and breaking-footer
    commits. Do not assume that a preset shared with the commit analyzer has a compatible writer;
    `conventionalcommits` 10.2.1 with release-notes-generator 14.1.1 emitted heading-only releases.
- Small release-protocol rule (strict): normal publication tags the exact CI-tested commit. Do not
  add release-time Git commits, tracked version/changelog updates, generated patch-version prose,
  package-version-dependent configuration loading, or a privileged `workflow_run` publisher.
- `release-manifest.json` owns policy only. Major zero is initial development; every stable major
  owns its own Bead/date approval; missing majors and disabled channels fail closed. Strict parsing
  belongs to the locked standard `semver` dependency, not a custom regex.
- Tracked package/HXML versions are development sentinels. Exact versions are injected only into the
  staged Haxelib package and bound to the tag/source SHA in `release-metadata.json`.
- Release artifact rule (strict): build the complete package twice and make the strict verifier
  compare every candidate ZIP byte with the separate independent rebuild. A broad allowed-directory
  list plus selected file checks is not a complete source-to-package proof because extra or changed
  bytes can hide below an allowed root. Also ship exact file-by-file source records needed by an
  offline package reviewer; do not make release evidence depend on a mutable branch URL. Run package
  smoke against the exact verified ZIP, then compare hosted state/size/SHA-256 to the approved local
  ZIP and checksum. Published releases and remote version tags are immutable; never move/delete a
  remote version tag to recover.
- If a valid tag lacks a complete GitHub Release, use existing-tag repair from `docs/release.md`;
  never advance the version merely to escape partial publication.
- Treat `docs/release-reference-architecture.md` as the reference contract for sibling compiler
  repositories. Reuse its ownership and lifecycle invariants, but inventory and adapt each repo's
  version surfaces, package format, stable-graduation evidence, and application pressure test rather
  than copying haxe.rust-specific paths blindly.

- Snapshot-update gotcha: preserve existing `intended*/stdout.txt` when `--update` skips runtime execution or `cargo run` fails. Let the generated-file sync remove obsolete files while protecting excluded stdout; replace the expectation only after a successful explicit runtime update.

- Consumer QA checkout selection: the compiler-owned smoke wrapper must set the app's documented
  `HAXE_RUST_ROOT` to its own checkout. A linked worktree run must not silently test the
  sibling main checkout. Keep `test/scripts/codex-hxrust-selection.test.js` wired before
  consumer QA and inspect the application's emitted compiler identity before counting evidence.
- Live shell script edits: do not modify a shell script while a process is executing it.
  Bash can read later commands from the changed file and fail after successful child work.
  Wait for the owner to exit, then start a fresh invocation; retain the interrupted run as failed.
