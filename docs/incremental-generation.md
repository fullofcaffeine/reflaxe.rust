# Incremental Rust generation (haxe_rust-qpam)

Goal: a warm compile-server rebuild after a one-module edit should take well under a second. Today every
request regenerates the whole program, so a warm request costs nearly as much as a cold one.

This document is the design for steps 8-10 of that plan. Steps 6 (find which modules Haxe re-typed) and
7 (output does not depend on module order, `npm run test:module-order`) are done.

## Status

| Step | State |
|---|---|
| 7 | Done: `-D reflaxe_rust_reverse_module_order`, `test/scripts/module-order-independence.test.js` |
| 8a | Done (haxe_rust-cddt.4): `reflaxe.rust.facts.FactReadLog`, `FactQuery`, `ProgramModules`, `-D reflaxe_rust_facts_log`, `test/scripts/facts-read-log.test.js` |
| 8b | Done (haxe_rust-cddt.5): memo frames for the shared caches, `stored-field` question, `-D reflaxe_rust_facts_no_memo` check |
| 8c | Done (haxe_rust-cddt.7): `-D reflaxe_rust_retyped_log` (`RetypedLog`), `output-file` rows, `test/scripts/incremental-explain.test.js` |
| 8b+ | Part 1 done (haxe_rust-cddt.6): `shape`, `struct-kind`, `catch-subtypes`; the test's known gaps are empty, but the reads listed below are not logged yet |
| 8d-1 | Done (haxe_rust-cddt.9): `reflaxe.rust.facts.EffectLedger` keeps the count effects of lowering per unit (used module paths, owned arrays, value structs, generated Dynamic crossing facts, lowering's optimizer counters, the main class, the output file); end-of-compile output reads the merged ledger. `-D reflaxe_rust_effect_ledger_log`, `test/scripts/effect-ledger.test.js`, and the order test compares ledgers |
| 8d-2a | Done (haxe_rust-cddt.10, part 1): `RustOutputIterator` opens the unit that lowered each file while it transforms and prints it. The print-time passes' optimizer counters and raw-expression counts are ledger effects (`CompilationContext` keeps no counters), the `metal-island` question is logged, and the logs are written after the last file |
| 8d-2b | Done (haxe_rust-cddt.10, part 2): `RustSourceMap.beginEncoding/encodeFile/joinFiles`. The output iterator encodes each file when its last chunk is printed and records the file's source-map JSON (`source-map`) and its length and SHA-256 (`printed`) on the unit; `rust-source-map.json` is joined from the ledger. A file several units print is recorded by the last of them, so such units cannot be reused |
| 8d-3a | Done (haxe_rust-cddt.11, part 1): crossing uses in the ledger (`crossing-use`); `RustSavedCrossingTracker.tally` recomputes the counts from them: an ordinary use is consumed; an action of a repeated definition is consumed once if any emission used it, and its other uses are replays. That needs no "primary" emission and equals the first-come counters whenever the first emission used the action. Every build compares the tally with the live counters and checks that no ordinary base key and no replay emission is used by two units; each failure is an internal compiler error. The fixtures and the order test found no uneven family and no shared cursor (R7) |
| 8d-3b | Done (haxe_rust-cddt.11, part 2): a unit's own warnings (unresolved monomorph, unmapped `@:coreType`, `rust_debug_string_types`, `rust_debug_metal_raw`) go through `EffectLedger.warning`, which shows them as before and records them in the unit with Haxe's exact position. Both fallback warnings are `once` per position (`file:min-max`): shown for the first unit that meets it, recorded by every unit that meets it (the `@:coreType` one used to repeat at every conversion). A class-trait method slot whose computation warned is no longer cached, so each asking unit meets the warning. The other warning sites are whole-compilation checks, marked `// effect-ledger: request-level`; a source check in `effect-ledger.test.js` keeps new sites honest. Under `-D reflaxe_rust_facts_log`, a cache frame that saw an effect and is kept stops the build (`FactReadLog.noteEffect`); the order test found none, and the Fable review found the method-slot case above. Warnings raised outside any unit are not kept (that code runs every request); the dump lists them under `request`. Not captured: Reflaxe's own warnings in `vendor/reflaxe` (one is per field) |
| 10a-1 | Done (haxe_rust-cddt.12): `answerFact(query, key)` answers every logged question from its key alone. Under `-D reflaxe_rust_facts_log` each recorded question is asked again at the end of the compilation, with the lowering caches emptied as in a later request, and a different answer stops the build. A key that two declarations share (an extern's `@:native` path equal to a class path) has no answer, so a unit that read it will not be reused. `FactReadLog.pause` keeps reads out of every unit while the compiler asks (changed in 10a-2: cache frames keep collecting reads). See section 4a |
| 10a-2 | Done (haxe_rust-cddt.6): questions `overrider-bounds`, `program-has-structs`, `struct-mutating` and `representation-digest`; `shape` recorded at member-list reads outside the unit's ancestry (`facts/ClassShape`); `FactReadLog.pause` detaches the unit instead of stopping frames. See the notes above |
| 10a-3 | Done (haxe_rust-cddt.13): `incremental/UnitCache` under `-D reflaxe_rust_incremental_check`. The compile server keeps each unit's text, effects and reads; the build hook marks each class and enum with a token unique to its typing, and an entry holds only while its type carries the entry's token; the plan at the end of `onCompileStart` checks the reads; at the end of output every entry that held is compared with the fresh unit. `-D reflaxe_rust_incremental_log` writes `incremental_log.txt`. Nothing is reused yet. See the notes above |
| 10a-4 | Done (haxe_rust-cddt.14): reuse behind `-D reflaxe_rust_incremental`. A unit whose entry holds (reads unchanged, typing mark equal, not the main class, no other declaration of the request mapping to its file) is not lowered or printed: at its turn in the compile order, `RustCompiler.reuseUnit` installs its saved effects and reads and raises its saved warnings again, and the output iterator writes its saved text. See the notes above |
| 9a | Done (haxe_rust-cddt.16): `analyze/RepresentationUnitSummary`. Representation analysis scans each class, abstract implementation and enum into a summary of its own, and `merge` builds the snapshot. `-D reflaxe_rust_representation_split_check` also runs the old shared scan and stops on a difference; `test/scripts/representation-split.test.js`. Nothing is kept between requests yet (9c). See the notes below |
| 9c | Done (haxe_rust-cddt.17): `incremental/AnalysisCache`. Under the incremental defines the compile server keeps each unit's analysis summary and the reads its scan made (read-log unit `analysis:<kind>:<module>\|<path>`), and uses it instead of a scan when the unit carries the same typing mark, every read gets the same answer (`shape` now recorded for the unit's own members and for constant-name reflection on other classes, so dead-code elimination is seen), and the scan raised no late struct rejection. Abstract implementations and `@:generic` instances are always scanned. Under `reflaxe_rust_incremental_check` every unit is scanned and compared with the saved summary that held, and the merged snapshot with the one merged from saved summaries. `incremental_log.txt` gains one `analysis:` line per unit. Design and results in section 3.5 |
| 9b | Done (haxe_rust-cddt.18): design in section 3.6. 9b-0 (shared body decodes, per-class validator reset, finer phase marks) and 9b-1 (`incremental/StartupCache`, the rules and bookkeeping of 9c for any start-up pass; the borrow-region check as its second client, read-log units `borrow:class:<module>\|<path>`), 9b-2 (the value-struct body walk split by class and replayed in class order; `-D reflaxe_rust_startup_split_check` compares it with the single walk, `test/scripts/struct-inference-split.test.js`), 9b-4 (crate-visible field keys and the Dynamic field-name scan saved per class, read-log units `visible:` and `dynamic-use:`; both merge by union, so no split check is needed) and 9b-5 (each class's and enum's after-typing capture saved, log units `after-typing:`; `test/scripts/support-crate-boundary.test.js` reuses a support-crate request across an edit and still finds a conflicting second declaration) are done. Warm codex request: 9b-4 takes the two passes from 0.55 s to 0.12 s, but about 0.15 s of body decodes they did moves to the next pass that reads bodies (explicit struct validation), so the net saving is about 0.25 s; 9b-5 takes the capture from 0.29 s to 0.10 s. Reflaxe's per-declaration type-usage walk (0.4 s) no longer runs for reused classes and enums (it still runs for lowered ones and for every typedef and abstract). The scan for internal helper imports skips files that mention no internal root (0.3 s on cold and warm requests). The reserved-metadata check (`@:rustNativeWrapper`, which has no planner yet) is saved per class with its `shape` (log units `reserved:`): 0.21 s to 0.09 s warm, with the body decodes it did moving to the value-struct body walk. 9b-3 saves each user class's body walk (log units `structs:`, question `struct-inference-input`): warm codex 0.81 s to 0.05 s, all 19 saved walks equal to a fresh walk under the check; an explain step that adds a candidate rescans every walk. The send-sync check is saved per class too (log units `send-sync:`; a reused class's warnings are reported again in program order, and `test/scripts/compile-server-rebuild.test.js` requires a reused class's warning to match a cold compile): warm codex 0.24 s to 0.05 s, and typed body decodes fall from 733 to 99 (0.16 s to 0.03 s), because no start-up pass reads a reused class's bodies any more. On a warm codex request the start-up passes before lowering now take about 1 s, 0.64 s of it representation analysis of the re-typed class and the merge |
| 10b | Planned, see sections 4a and 6 |

Found while reviewing 8d-1, for step 10:

- `enforceNoHxrtEligibility` reads `snapshotUsedModulePaths()` from inside every unit, so it sees the
  totals of the units lowered so far. Step 10 must add the effects of reused units before it lowers the
  first unit, or `rust_no_hxrt` diagnostics will depend on which units were reused.
- Typedef and abstract units have ledger rows (`used-module`) but no `FactReadLog` or `RetypedLog` unit.
  Step 10 must always run those hooks, or save and check them like classes.
- The output iterator derives a file's unit from its declaration (`RustCompiler.declarationKey`), so a
  reused unit's saved file must still arrive with its `baseType`.
- `RustSourceMap.joinFiles` keeps only the digests of files encoded in this request for the next one.
  A reused unit's file is not encoded, so its digest would be computed again when it is next printed.
  Step 10 should carry those entries forward, or take the hash from the unit's `printed` value.

What 8c added:

- `RetypedLog` adds a global `@:build` hook under `-D reflaxe_rust_retyped_log` and writes
  `retyped_log.txt`: the classes and enums Haxe typed in this request. Each unit's read log also names
  its output file (`output-file`, not a question and not part of the changed-answer check).
- The hook cannot see two kinds of type: `@:generic` instances (built without build macros) and types
  Haxe loads before the initialization macro (`haxe.Exception` and other std types). `RetypedLog` keeps a
  `@:persistent` set of every type the hook has seen in the server's lifetime and lists any lowered unit
  outside it as `not tracked`, so step 10 must lower those again on every request.
- `incremental-explain.test.js` copies `test/contract/incremental_explain`, compiles it through a
  compile server the test owns, and applies 13 edits. After each, every changed file under `src/`
  (except the crate root) must belong to a unit that is re-typed or not tracked, or one of the unit's
  previous answers must be different now. A row that only appears does not count: step 10's check asks
  the old questions again, and none of them changed. The server's output must equal a cold compile, each
  unit must write its own file, and on the first request every lowered unit must be listed. Most steps
  pin units Haxe must not type again, so a hook that reported everything could not explain everything.
- Explained: a body edit, a new subclass in another module and its removal, a private-field read from
  another module, a field read through a `Dynamic`, a new class in a nested package, a typedef edit (its
  users are typed again, R4), an enum edit, an abstract method edit (its `_Impl_` class is typed again)
  and a `@:generic` class edit (the instance is not tracked).
- Found unexplained by the first version of the test, and closed in 8b+ part 1 by three new questions
  (the test's `knownUnexplained` is now empty):
  - R2: removing the last call to `StringMap.exists` changed `src/haxe/ds/string_map.rs`, with
    `StringMap` not typed again. `shape` (each class's kept member names, digested) now changes.
  - Storing a `Point` in a `Dynamic` stopped inferring it as a value struct and changed `point.rs` and
    `holder.rs`. `struct-kind` (every inferred-set lookup in `RustStructPolicy`) now changes.
  - A second subclass of `Fault` changed `catcher.rs` (`catch (f:Fault)`) without changing
    `class-has-subclass`. `catch-subtypes` (the concrete classes a typed catch accepts) explained it
    until haxe_rust-d51p: a catch now asks the thrown object, so its Rust no longer lists subclasses, and
    `object-target` explains the caught class's own generated conversion.
  - Found while closing these: a `haxe.Exception` subclass changes when dead-code elimination removes a
    base method, and a caller of `Names.foo_bar` changes when `Names.fooBar` is removed (both want the
    Rust name `foo_bar`). So `shape` also covers ancestors and the owner of every resolved member name
    (see the 8b+ notes below).
- Also found: a file with no unit (`src/string_map_storage_nullable.rs`, written at the end of
  generation) needs an owner in the effect ledger (8d), and two classes whose Rust module names collide
  (`Box` and `Box_` both write `box_.rs`) produce one file with two structs (haxe_rust-cu2r).

Where 8a differs from section 2:

- Each compilation reads Haxe’s list of surviving declarations once in `filterTypes`. The compiler
  uses that inventory for source ownership, class lookup, metadata, diagnostics and emission.
  The type registry includes the main class. The crate root declares only the other classes.
  The earlier after-typing snapshot stays separate so checks can still see removed declarations.
  A new server request builds a new inventory, even when it reuses typed modules. The compile-server
  test checks the read count before and after adding a module and compares the result to a cold build.
- There is no `ProgramFacts` class yet. The five questions are recorded where `RustCompiler` already
  answers them (`classHasSubclasses`, `needsCrateVisibility`, `dynamicFieldTable`,
  `rustNestedChildModuleDeclItemsForSegments`), so 8a moves no index. Moving the indexes into one
  owner belongs with step 9, which changes how they are built.
- `any-dynamic-field-name` uses the key `*`.
- The changed-answer check covers every lowered unit of one compilation, not only repeats inside
  one unit.
- `beginUnit` takes `(kind, key)`. The unit opens in `compileClassImpl`/`compileEnumImpl` around the
  whole call, so it is open before the `shouldEmit...` early return; a class that is not emitted asks
  no recorded question. There is no try/rethrow: errors go through `Context.error`, which ends the
  compilation, and `compileClassImpl` is never re-entered, so a unit cannot stay open into another.
- The typedef and abstract hooks emit nothing and get no unit. The output iterator is not wrapped yet;
  its one cross-module read (metal island) is part of 8b.
- `ProgramModules.all()` covers every `Context.getAllModuleTypes()` scan. Lists that Haxe hands to
  `Context.onAfterTyping` callbacks are not reversed; those callbacks only fill sets and report
  diagnostics.
- Class keys print a top-level class as `.Name` (for example `.String`). That is the compiler's existing
  `classKey`; normalize it before step 10 persists keys.
- With the log on, `module-order-independence.test.js` compares the read logs too, and requires them
  to be identical in both orders for all 14 fixtures. Order alone cannot reveal a cache filled before
  lowering starts, so the test also compiles each fixture with `-D reflaxe_rust_facts_no_memo` (8b).

What 8b added, and where it differs from section 2.4:

- `FactReadLog.openFrame`/`closeFrame`/`replaySaved` are the memo frames. A cache shared by all
  classes opens a frame before it computes a value and closes it on every path afterward. When the
  cache keeps the value, the frame's reads are saved under the cache name and key; a later hit replays
  them into the asking class. Frames nest, and they collect reads even when no unit is open, so a value
  computed before lowering still reports its reads to each class that uses it.
- A hit goes through `FactReadLog.useSaved(cache, key)`, which replays and returns true. Under the
  test-only `-D reflaxe_rust_facts_no_memo` it returns false, so every framed value is computed again
  where it is needed and every read is recorded directly.
- Frames wrap five caches: the Rust type cache (`rust-type`, only when the result is cacheable),
  representation decisions (`representation-decision`), trait method slots
  (`class-trait-method-slot`), Rust names per class (`rust-names`) and declaration kinds in
  `RepresentationTypeAnalyzer.sourceKind` (`declaration-kind`). The hidden reads were found by probing
  call stacks under `-D eval-stack`: the first two were the ones that made logs depend on module order.
- `varFieldHasPhysicalStorage` is recorded as its own question, `stored-field` (key
  `pack.Name::field`), on every call, cached or not. Its answer depends on subclasses anywhere in the
  program, so it is a whole-program question itself rather than a cache around one.
- Checked:
  - The order test is strict (no known differences).
  - Each fixture's Rust and read log under `-D reflaxe_rust_facts_no_memo` must equal the normal build's.
    This is what covers caches filled before lowering: the start-of-compile representation analysis fills
    the declaration-kind cache, so every class hits it in either order, and removing its replay changes
    no order comparison. It does change the recompute comparison (checked with a mutant that breaks
    that replay). The recompute comparison only covers caches whose hits go through `useSaved`: a
    shared cache that was never wrapped answers the same way in both builds, so a new cache filled
    before lowering needs review, not just tests.
  - All 184 snapshot cases give identical output in both orders.
- Safety rules: a unit that starts while a frame is open, and a frame closed twice or out of order, stop
  with an internal compiler error. Frames are not closed when an error escapes a computation; today
  every such error ends the compilation, and the unit check catches a frame left open otherwise.
- When value-struct inference rejects late uses, `RepresentationTypeAnalyzer.resetCaches()` clears the
  analyzer caches in the middle of a compilation, but not `rustNamesByClass`, `physicalVarFieldCache` or
  the saved reads. That is consistent: saved reads replay only while their cache entry exists, and an
  entry computed again after the reset saves fresh reads. A stale answer replayed from a surviving entry
  would trip the changed-answer check. All of these are per compilation (`RustCompiler` fields, or
  cleared by `FactReadLog.reset`).
- Step 10a-2 (haxe_rust-cddt.6) added `overrider-bounds`, `program-has-structs`, `struct-mutating` and
  `representation-digest`, and records `shape` where lowering reads the member list of a class outside
  the unit's ancestry and dead-code elimination can change it: a constant `Reflect.field`/`hasField`/
  `setField`, the `toString` lookup of string conversion, and the `#[derive(Debug)]` check of a field's
  class. `overrider-bounds`, `hasField` and the derive check each have a test edit that only they
  explain. For `program-has-structs`, `struct-mutating` and `representation-digest` no such edit is
  known: the flag only enables rewrites that `struct-kind` already explains, a struct's mutating set
  comes from its own module and nested explicit structs (re-typed transitively), and every input of a
  saved action is re-typed or asked again by lowering. They stay as safety nets, and the facts test
  shows each is compared. A Fable sweep of every member-list read sorted the rest:
  - Reads of a class the unit's typed code references are covered by re-typing. Haxe's server re-types
    a module when any module it depends on changes, transitively (an edit to a method body two calls
    away re-typed every class on the chain). Only dead-code elimination escapes that, hence `shape`.
  - Reverse and whole-program scans are covered by `crate-visible-field`, `dynamic-field-name`,
    `stored-field` and `overrider-bounds`. Reads before units start feed diagnostics, struct-kind or
    metal-island, or the main unit.
  - The main unit embeds whole-program lists (the reflection and subtype registries, the test module)
    with no question, so it is always lowered (step 10a rule 3).
  - The main class is fixed by `-main`, which is part of the cache's build key, so it needs no question.
  - Saved Dynamic crossings and owned-array decisions are covered by `representation-digest`.
- `shape` is recorded for the class, its superclasses and every interface they implement, at the start
  of the class's unit and inside the `rust-names` frame, so every unit that resolves a member's Rust name
  logs the owner's shape too.
  - A subclass's Rust repeats inherited methods: when the last call to `details()` on a `haxe.Exception`
    subclass goes away, the subclass's file changes although only the base class lost the method (test
    step "remove the last use of a std base-class method"; it fails with the class's own shape only).
  - Member Rust names are made unique over the kept members: removing `Names.fooBar` renames
    `Names.foo_bar` in every caller (test step "remove a member whose Rust name another member shares";
    it fails without the `rust-names` record).
- `FactReadLog.mute`/`unmute` leave a fail-closed check's reads out of the log (the struct type set that
  `rejectRustStructInReferenceType` builds from every class). Starting a unit or opening a cache frame
  while muted, and an `unmute` without a `mute`, stop compilation with an internal compiler error.
- Step 10a-3 (haxe_rust-cddt.13) added the cache and its check, as section 4a.2 describes, except
  that rules 1 and 2 (the build hook removes entries; the hook has seen the type) became one rule: the
  type carries the entry's typing mark. Findings:
  - Haxe's compile server restores each cached class's metadata to its state after typing at the start
    of every request, so metadata added later does not stay (observed: a mark added when the entry was
    stored was gone in the next request for every class, never for an enum). Metadata the build hook adds while Haxe builds the class is part of that state, so the
    hook marks every class and enum with a token unique to the typing (`@:reflaxeRustTyping`), and an
    entry holds only while its type carries the entry's token. That replaced two hook-based rules, which
    a Fable review showed were unsafe:
    - Eviction by name missed `@:native`: the hook knew a class by its declared path, the unit by its
      `@:native` path, so a class that took over a deleted class's path reused the deleted class's Rust
      (test step "replace a class by one that takes its path with @:native"). The retyped log now
      records both paths.
    - "Seen once" is not "seen on every typing": a type an initialization macro types before the hook
      exists was typed again with no eviction. Such a type now has no mark (`not tracked`; test check
      "edit Early, which the initialization macro types").
    - A second Fable review could not break the marks: macro-defined types (`@:genericBuild`,
      `Context.defineType`) are marked when built and get a new token when their module is typed again,
      enum abstracts' implementation classes keep theirs, and a macro that removes the mark makes the
      class `not tracked`. Not supported: Haxe's experimental `Retype` module check policy, which types
      a module again in place and would keep the old marks.
  - `@:persistent` values survive an edit to the compiler's own source (a probe edit kept 22 entries).
    The build key therefore holds a fingerprint of the compiler's `.hx` files (path, size and
    modification time, about 160 files), besides the Haxe version, the working folder, the command-line
    arguments, the class paths and the defines. Log and check switches and an editor's `--display`
    position are left out, so a display request between two builds keeps the cache.
  - A different define set makes Haxe start a new macro context, so the cache is empty. Haxe keeps each
    define set's typed classes with their marks, so after switching back the first request stores
    entries again and the second reuses them (haxe_rust-cddt.15, found with the hook-based rules, where
    every unit stayed `not tracked` until the server restarted).
  - The plan asks every saved read through `answerFact` before any unit lowers. Every answer is ready
    then: the snapshots `answerFact` reads (representation crossings, owned arrays, the metal-island
    modules, the inferred structs, the class index) are built in `onCompileStart`, and nothing writes
    them during lowering (also checked by the review). Answers computed by the plan fill the lowering
    caches with their reads, as lowering itself would. No cache keeps a value whose computation recorded
    an effect (closing such a frame is an internal compiler error), so a warning the plan silences is
    raised again by lowering.
  - A check difference also empties the cache, so the next request starts clean.
  - Rule 5 (one unit per file) is decided again in every request, from that request's files. Files are
    one per class, so only a path collision shares one. Step 10a-4 must still decide it before reusing,
    because a reused unit is not lowered.
  - With the check on, all 18 edit steps of `incremental-explain` pass, and in each step every unit the
    step names as not typed again is reusable when its file did not change.
- Step 10a-4 (haxe_rust-cddt.14) turned reuse on behind `-D reflaxe_rust_incremental`, following section
  4a.2's request flow with these changes and findings:
  - Effects are installed at the reused unit's turn in the compile order, not all before lowering starts.
    The totals that `enforceNoHxrtEligibility` reads inside every unit then grow exactly as in a cold
    compile, and no "planned unit never reached" check is needed. The warnings its lowering raised are
    raised again at the same point, and the output iterator raises the ones its printing raised at the
    unit's turn to print (`UnitWarning.printed`), so messages and `once` keys keep a cold compile's order.
    Print-time counts and values go in at the turn to lower; only end-of-compile output reads them.
  - The decision is made in `compileClassImpl`/`compileEnumImpl` with the live declaration: the plan's read
    verdict, the typing mark, `isMainClass`, `shouldEmitClass`, and the shared-file rule, which counts the
    files of every class and enum in the compile list (`plannedOutputFiles`).
  - Reflaxe keeps the empty file the reuse path returns with the live declaration; the output iterator
    writes the saved text. Nothing reads the lowered files except the iterator.
  - `tallyDifferences` is skipped when a unit was reused (risk R7): the live counters miss the reused
    units' uses, and the ledger tally, which has them, still checks every action.
  - A reused file is not encoded again, so the source map's digest memory (`previousDigests`) forgets it;
    when the unit is lowered again later, its digest is computed once more. Only a cost.
  - Two emitted classes can map to one file only through a `@:native` path collision, which generates
    invalid Rust (duplicate definitions) and, under the read log, stops with an internal error because
    both classes share a key (haxe_rust-6fgj: report a compile error instead). The shared-file rule stays
    as a safety net.
  - Fable's review of the reuse commit found no wrong Rust, but three ways the claim "a warm request writes
    and says what a cold compile writes and says" failed, all fixed here:
    - Trait bounds that a base class takes from its overrides (`overrider-bounds`) are computed by
      scanning the override bodies. The reads and warnings of that scan were recorded in the base class's
      unit, so a reused base kept those of an override body that had since changed, while its answer
      stayed the same; a replayed warning could point at code that no longer exists. The scan now runs
      with the read log paused and warnings quiet (`overriderGenericContractsDetached`); the override's
      own unit meets them when it lowers. Step "mention a new type in an override without changing its
      bounds" covers it.
    - Haxe lists cached modules in another order than freshly typed ones, so a warm request lowered and
      printed in another order and its warnings came out in another order, with or without reuse.
      `DceLiveness.keptInCompileOrder` now sorts by declaration, so every request uses one order.
    - A reused unit did not register its module's position for module-level diagnostics; the output
      iterator now registers it for every unit.
  - Measured on codex-hxrust (24 units, 16,000 lines of Rust), warm request after a comment edit of the main
    module, CPU seconds after Haxe's startup: about 11.4 without reuse and 6.2 with it. The first
    measurement showed reuse slower than no reuse: the plan spent 3.6 s answering `crate-visible-field`,
    because `classFieldByKey` fetched a class's whole member lists (`statics.get()`, `fields.get()`, which
    the macro interpreter copies on every call) for each question. `classMembersByHaxeName` keeps them per
    class for the compilation; the plan now takes 0.05 s. With `-D reflaxe_rust_phase_times=<file>` the
    phase report goes to a file (a server request does not show the server's stderr) and lists the plan's
    time per question kind. What remains is mostly the start-up analyses (representation analysis about
    2.5 s, value-struct inference 0.8 s, crate-visible keys 0.4 s), which step 9 targets, and the main
    class, which is always lowered.
  - Tests: `incremental-explain` runs every step twice, with the check and with reuse; in reuse mode the
    server's whole tree (read log included) must equal a cold compile after every step, with 3 to 25
    units reused per step. `compile-server-rebuild` adds five reuse requests on a metal-profile program whose
    helper class raises a print-time warning: the tree (effect ledger, read log, source map, metal
    reports) and every compiler message must equal a cold compile's, and the reused helper shows its
    warning again.

- Step 9a (haxe_rust-cddt.16) split representation analysis per unit, as section 3.3 proposes, with no
  reuse yet:
  - `collectUnitSummaries` runs the old scan with the shared state scoped to one unit: the decisions,
    coverage, crossings and their numbers, owned-array findings per method body, anchored crossings, and
    the expression-identity maps. A default argument, constructor default or read-only static constant
    that the unit's code reaches is scanned into a summary of its own, filed under the declaring module
    as before, once per unit that reaches it (the shared scan did it once per program). `merge` takes
    the first copy and requires every later copy to describe the same decisions and crossings.
  - Units can share a position, and so a crossing base key or an owned-array key, in two ways. Haxe
    gives inlined code the call site's position unless `-D keep_inline_positions` is set, so inlining
    shares one only under that define (or in macro-built code that reuses one position). And the
    instances of a `@:generic` class share their fields' positions and module. `merge` repeats what the
    shared scan did in each case:
    - a crossing's action number is given again in merge order, per base key, so the second unit's
      actions follow the first's (and each summary's numbers must run 0, 1, 2... in save order);
    - a crossing saved for an anchor (a `Reflect.field` result) is kept once per program, by its label
      and base key;
    - a method body's owned arrays come from the first unit that scanned that body (the field's name and
      range), so a `@:generic` method's array is judged once, as before; the counts of the bodies taken
      are summed before a key shared by two declarations (inlined code in classes of different modules:
      the key has no module path) excludes its group.
    - One order differs: `merge` takes a unit's crossings and then those of the definitions it reached,
      where the shared scan took a definition's at the point the unit reached it. That matters only if a
      unit and a definition it reaches save crossings under one base key or one anchored key, which
      needs shared positions inside one module; the check would show it (`describeCrossing` prints the
      action number and the repeated-definition family), and no program is known to reach it.
  - A program whose two units share a crossing does not build today, before or after this step: it stops
    at the cross-unit guard of 8d-3a (haxe_rust-ijrg; giving each unit its own base keys would fix it and
    remove the renumbering), or earlier: inlined code from another module that becomes Dynamic under the
    define (haxe_rust-a050), and a `@:generic` method that boxes a value (haxe_rust-2jbo).
  - Section 3.2's uncertain point holds: a definition's crossings never share base keys with a unit's own,
    because they are filed under the declaring module and position.
  - The late struct rejection (a Dynamic crossing of an inferred struct that only representation analysis
    finds) reruns the whole analysis as before. No program is known to reach it: the struct validator
    finds those crossings first, and AGENTS.md treats a rerun as a missing validator rule.
  - The check passes on all 168 snapshot cases and on codex-hxrust. The test covers a default argument,
    a constructor default and a read-only static constant each reached from two units, an inlined owned
    array in three classes of two modules, a `@:generic` method's owned array, an accepted and a demoted
    inferred struct, and (in programs that then stop in lowering) a renumbered crossing and an anchored
    crossing kept once, in both module orders. It has no fixture for a definition reached from another
    definition. The check compares the split scan with the same code run unsplit, not with the code
    before this step; the snapshot suite guards that.
  - Fable's review of the first commit found the `@:generic` owned-array case (the merge excluded the
    array, so the instances' Rust changed from `Vec` to `hxrt::array::Array`) and the anchored-crossing
    case; both are fixed as above.
  - For step 9c, which keeps summaries between requests, the review notes that a summary does not yet
    hold everything a scan does: a late struct rejection (`onInferredStructCrossing`) is a side effect,
    so a unit that raised one must not be reused, or the summary must record it. A definition's summary
    is built from the declaring class's code and the call site's argument type (`defaultType`); Haxe types
    the calling module again when a module it depends on changes, which covers the first. `structMutation`
    (does a struct method mutate) is a whole-program answer the read log must cover.
  - Cost on codex-hxrust, six alternating cold runs each: representation analysis took a median of
    3.26 s before and 3.35 s after, within the run-to-run spread (2.8 to 3.7 s).

The rest of this document was written by reading `main` at `5de534ae`; `file:line` anchors refer to
that commit and will drift. `RC` means `src/reflaxe/rust/RustCompiler.hx`. Points that could not be
confirmed from the code are marked **Uncertain**.

## 0. The model in one paragraph

A class's Rust text is a function of three things: (a) its own typed code and
the typed code of the modules it depends on, (b) answers to questions about the
rest of the program ("does anyone subclass me?"), and (c) build settings. Haxe's
re-typed signal (step 6) covers (a): if a dependency changes, the dependent is
re-typed. Build settings (c) reset the macro context. So the only thing the
compiler must track itself is (b). Step 8 writes down every (b) question a class
asked and the answer it got. Step 10 reuses a class's old text only when the
class was not re-typed and every recorded question still gets the same answer.

The important split in the inventory below is therefore **forward reads**
(reading a dependency's declaration: safe, covered by re-typing) versus
**reverse or global reads** (facts that another module can change without this
module being re-typed: must be logged).

## 1. Inventory

### 1.1 Facts that per-module lowering reads about other modules

Legend for "log cost": **cheap** = the answer is already a Bool or short string
keyed by a class or field key; **digest** = the answer is a list or structure,
log a sorted join or short hash; **hard** = the read is hidden behind a
cross-class memo cache or a static, needs the memo-frame mechanism of section 2.4.

#### Group A. Program shape (which declarations exist and are emitted)

| Fact | Main access points | Reverse? | Log cost |
|---|---|---|---|
| Planned user classes and enums (sorted) | `plannedUserClasses/Enums` RC:339-340, filled by `planGeneratedRootModules` RC:5318 from `discoverUserClassesForModules` RC:7195 and `discoverUserEnumsForModules` RC:7752; read through `getUserClassesForModules` RC:7191 (callers RC:903, 4550, 6002, 8025, 22118) | yes | digest, but see below |
| Child `mod` declarations of a nested module | `rustNestedChildModuleDeclItemsForSegments` RC:5988 (callers RC:4600, 4611, 4618, 4936) via `rustAllGeneratedModuleSegments` RC:6000 | yes: a new class in `a.b.c` changes the text of `a/b.rs` | cheap if keyed per parent: `child-modules(parent segments) -> sorted child names` |
| Is a class or enum emitted | `shouldEmitClass` RC:5104, `shouldEmitEnum` RC:5134; inputs are the class's own file and `noHxrtEnabled()` | no (own declaration plus settings) | not needed |
| Which module types survived dead-code elimination | `filterTypes` RC:5234, `DceLiveness.keptModuleTypes` `analyze/DceLiveness.hx:53` | yes | see risk R2 |
| Main class | `isMainClass` RC:5037 (13 callers), `resolveMainClass` RC:5045 | global, but fixed by `-main` | cheap; one `main-class -> key` entry |
| Unique printed declaration paths (type-key prefixes) | `uniqueDeclarationPaths` RC:25731, `collectUniqueDeclarationPaths` RC:25741, used by `rustTypeCacheKey` RC:25603 | yes in principle (a second declaration with the same printed path), but it only gates a cache key, not output | not logged; keep recomputing per request (cheap, O(types)) |
| Extra Rust source modules | `extraRustSrcFiles` RC:335, read in main only (RC:4546, 4555) | global | main is always regenerated (section 5) |

Only the main class reads the whole class and enum list (RC:4550-4551). Other
classes read it through narrower questions (children of my module, do I have a
subclass). So the list itself never needs to appear in a non-main read log.

#### Group B. Class hierarchy, reverse direction

| Fact | Main access points | Log cost |
|---|---|---|
| `classHasSubclasses(C)` | index built lazily in `ensureSubclassIndex` RC:22112, query RC:22130; 17 direct call sites plus `isPolymorphicClassType` RC:22071 (41 callers), `classTraitParent` RC:22617, `classNeedsHxObjectImpl` RC:22205, and passed as an oracle into `RepresentationTypeAnalyzer` (RC:2145, 2173, 2253, 2488) | cheap at the query; **hard** overall because it is consumed inside `toRustType`'s cache (`rustTypeByCacheKey` RC:25581), `representationDecisionByTypeKey` RC:2152, `classTraitMethodSlots` RC:343/22709, and the static `RepresentationTypeAnalyzer.declarationKinds`/`decisionsByInput` (`analyze/RepresentationTypeAnalyzer.hx:905-911`) |
| Generic bounds contributed by overriding methods in subclasses and implementers | `rustGenericParamsForClassTraitMethod` RC:9642 scans `getEmittedClassesForTypeIdRegistry()` RC:9648 | `overrider-bounds(owner.method/arity) -> each override's printed generic parameters` (done in 10a-2) |
| Default values that an overriding method replaces with others (haxe_rust-ur44) | `overriddenDefaults` scans the emitted subclasses of the trait's class | `overridden-defaults(owner.method/arity) -> positions joined by ","` |
| Bounds a type parameter needs because generic code converts its values to Dynamic (haxe_rust-foaf) | `genericNeedsOf`, solved once per request by `analyze/GenericNeedAnalyzer` | `generic-needs(parameter key) -> needs`, and key `*` -> whether the crate has the `hx_box` module |
| Is a class or interface caught by type, or converted to from a `Dynamic` | `isObjectTarget`, read by each class for its supertypes (`emitObjectConvert`) | cheap: `object-target(classKey) -> 0/1` |
| Does any subclass (or main) touch a stored field | `varFieldHasPhysicalStorage` RC:7939, subclass scan RC:8024-8030, memo `physicalVarFieldCache` RC:513 | cheap: `stored-field(classKey::field) -> 0/1`; the memo is keyed by exactly this, so tap at the memo |
| Class trait method slot | `classTraitMethodSlot` RC:22707; walks **up** the chain, so it is a forward read, but each step asks `classHasSubclasses(parent)` through `classTraitParent` | covered by logging `classHasSubclasses`; no separate entry needed if memo frames are in place |

#### Group C. Access and visibility

| Fact | Main access points | Log cost |
|---|---|---|
| Private field accessed from another class (needs `pub(crate)`) | built by `collectHaxeCrateVisibleFieldKeys` RC:6260 (whole-program body walk, 0.27 s); query `needsCrateVisibility` RC:6337; 8 callers (RC:4701, 8464, 8620, 9347, 9380, 9442, 9457) | cheap: `crate-visible(classKey#field) -> 0/1` |

#### Group D. Representation decisions

| Fact | Main access points | Log cost |
|---|---|---|
| Is class K a value struct, and which kind (explicit, inferred Copy, inferred Clone) | static `RustStructPolicy.isRustStruct/isInferredRustStruct/isCloneStruct/...` `analyze/RustStructPolicy.hx:83-135`; 45 call sites in RC and more inside analyzers; set by `inferValueStructs` RC:2451 and `installValueStructInference` RC:2462 | cheap per query (`struct-kind(classKey) -> none/explicit/copy/clone`), but **hard** to place: it is a static with no compiler instance, and it is also consumed under the type caches |
| Saved value struct record | `savedValueStructs` RC:490, `requireSavedValueStruct` RC:8425 | covered by `struct-kind` |
| `programHasRustStructs` | RC:885, read at RC:879, 925, 935, 10479, 10799, 12266 | cheap: one global Bool. It gates checks, and I did not find a place where it changes output, but log it (one entry) |
| Saved Dynamic crossing for an expression | `consumeRepresentationCrossing` RC:2166 -> `RustSavedCrossingTracker.consume` `analyze/RepresentationAnalysisSnapshot.hx:328`; callers RC:13052, 16300 | The saved action is keyed by module path + file + bytes (`baseKeyFor` `RepresentationAnalysisSnapshot.hx:244`), so it belongs to the module being lowered or to a dependency (inherited method bodies, defaults). Log `crossing(baseKey#ordinal) -> decision key`; cheap |
| Saved owned local array | `savedOwnedLocalArrays` RC:480, read RC:12696 | cheap: `owned-array(key) -> decision key or none`. This one is truly cross-module: see section 3 |
| Decision for a type | `representationDecisionForType` RC:2129 (12 callers) | derived from `classHasSubclasses` and `struct-kind`; no own entry |

#### Group E. Dynamic and reflection

| Fact | Main access points | Log cost |
|---|---|---|
| Field names used on a `Dynamic` anywhere in the program | `scanEmittedBodiesForDynamicUse` RC:7328 (whole-program body walk, lazy, not in the phase table), `dynamicFieldAccessNames` RC:7321; consumed per class by `dynamicFieldTable` RC:22276-22295 | cheap if asked per name: `dynamic-field-name(name) -> 0/1` plus `any-dynamic-field-name -> 0/1`. Today the consumer takes the whole map; the facts API should expose the per-name question |
| Reflection registry needed, and its plan | `needsReflectionSupport` RC:7294, `getReflectionRegistryPlan` RC:7433 (reads `Context.getAllModuleTypes()` RC:7435) | main only (RC:4595) |
| Subtype type-id registry | `emitSubtypeTypeIdRegistryItem` RC:7646 over `getEmittedClassesForTypeIdRegistry` RC:7244 | main only (RC:4902) |
| Type ids | `typeIdExprForClass` RC:23280, `fnv1a32` RC:23292 of the class key | pure function of the key; nothing to log |

#### Group F. Other

| Fact | Main access points | Log cost |
|---|---|---|
| Metal island module set | `metalIslandSnapshot` RC:512/2785, passed into `RustBuildContext` RC:1513, read per module by `MetalRestrictionsPass.hx:43` at print time | cheap: `metal-island(module label) -> 0/1`. Note this read happens in the output iterator, not in `compileClassImpl` |
| `@:rustTest` wrappers | `collectRustTests` RC:6489 (scan RC:6586), `rustTestSpecs` RC:450 | main only (RC:6714) |
| Build settings | `compileFlag` RC:561, `profile` RC:355, `crateName` RC:311, `Context.defined(...)` throughout | constant for a macro context. Store one settings digest in the cache header as a guard, do not log per module |
| Rust names of another class's members | `ensureRustNamesForClass` RC:6048, `rustNamesByClass` RC:448 | forward read (owner and its ancestors); not logged |
| Base constructor bodies, inherited method bodies, callee defaults, read-only static initializers | RC:4619-4676 (`baseCtorCallsThisMethods`), `collectInheritedInstanceMethodShims` RC:23448, `calleeDefaultArguments` RC:8231, `staticReadOnlyConstantExpr` RC:6182 | forward reads; not logged |

#### The ~20 direct whole-program scans

These call `Context.getAllModuleTypes()` themselves: RC:1753, 1858, 1950, 1997,
2358, 2399, 2785, 2794, 3240, 6367, 6586, 7199, 7248, 7435, 7756,
`macros/CargoMetaRegistry.hx:65`, `macros/RustExtraSrcRegistry.hx:44`,
`analyze/DceLiveness.hx:53`, plus the after-typing capture RC:1480. None runs
inside `compileClassImpl` directly; lowering reaches RC:7199/7248/7756 only
through the cached lists above. They are step 9's subject (each becomes "merge
per-module summaries"), and step 8 only needs to give them one shared provider
so the reversal define covers them (Beads note (a)).

### 1.2 State that lowering writes and end-of-compile output depends on

| Effect | Written at | Consumed at |
|---|---|---|
| Used module paths (drives hxrt features, Cargo `hxrt` dependency line, `hxrt_plan.*`) | ledger `used-module`/`app-used-module` (8d-1), recorded by `collectTypeUsageFromCurrentModule`, called first thing in RC:4331, 4925, 4994, 5000; input is Reflaxe's per-module `typeUsage` built in `BaseCompiler.setupModule` `vendor/reflaxe/src/reflaxe/BaseCompiler.hx:647` | `createCompilationContext` RC:1510 -> `selectHxrtFeatureSelection` RC:1555; `renderHxrtDependencyLine` RC:1570 in `onCompileEnd` RC:3087; `emitHxrtPlanReports` RC:3687 |
| Consumed Dynamic crossings (counts per saved action, replay counts) | ledger `crossing-use` (8d-3a), one count per `RustSavedCrossingTracker.useKey` (replay emission id, saved action key), recorded by `consumeRepresentationCrossing` after a successful `consume`. The tracker's live cursors still choose what `consume` returns | `RustSavedCrossingTracker.tally` over the ledger total, read by `validateRepresentationCrossingConsumption` and `emitRepresentationCrossingAudit` |
| Used owned local arrays | ledger `owned-array` (8d-1; was `usedOwnedLocalArrays`) | `validateRepresentationCrossingConsumption` |
| Emitted value structs | ledger `value-struct` (8d-1; was `emittedValueStructs`) | `emitValueStructInferenceReport` |
| Compiler-generated Dynamic crossing facts | ledger `generated-crossing` (8d-1; was `generatedDynamicCrossingFacts`) | `emitRepresentationCrossingAudit` |
| Optimizer counters from lowering | ledger `optimizer-applied`/`optimizer-skipped` (8d-1; was `pendingOptimizer*ById`) | `createCompilationContext` -> `optimizer_plan.*` |
| Optimizer counters and raw-fallback counts from print-time passes | `CompilationContext.recordOptimizerApplied/Skipped/recordMetalRawExpr` (`CompilationContext.hx:97, 199, 217`) | `emitMetalFallbackSummary` RC:3192, `analyzeMetalViability` RC:3232, reports |
| Main markers | ledger `main` (8d-1; was `didEmitMain`), `mainBaseType`, `mainClassKey` in `compileClassImplTimed` | `onCompileEnd`, `onOutputComplete` |
| Crate scaffolding uses | `currentCrateScaffoldingUses` RC:635 | main only, RC:4900 |
| Output file placement | `setOutputFileDir/Name` RC:4341-4348, 4928-4929 | Reflaxe `OutputManager` |
| The Rust AST itself | `compiler.classes/enums/...` (Reflaxe `GenericCompiler.compileClass` `vendor/reflaxe/src/reflaxe/GenericCompiler.hx:75`) | `RustOutputIterator.next` `RustOutputIterator.hx:35-58`: transform, print, record source-map chunk |
| Source map | `context.recordSourceMapFile` `RustOutputIterator.hx:52`; encoded once at the last module `RustOutputIterator.hx:53-56` by `RustSourceMap.encode` `RustSourceMap.hx:473` (per-file sort, SHA-256 at :522) | `rust-source-map.json` |
| Remembered Haxe positions | `RustSourcePosition.rememberHaxePosition` (called from RC:2115 and the analyzer's `resolveOrigin`) | later diagnostics |
| Diagnostics (warnings) | 12 `Context.warning` sites in RC, for example the unresolved-monomorph warning guarded by `warnedUnresolvedMonomorphPos` RC:25929 | the user's terminal. A reused module must replay them or they vanish on warm builds |
| `_GeneratedFiles.json` and stale-file deletion | Reflaxe `OutputManager.recordOutputFile` / `deleteOldOutputFiles` / `recordAllOutputMetadata` `vendor/reflaxe/src/reflaxe/output/OutputManager.hx:330-400`: every saved path must be recorded each request or the file is deleted as stale | disk |
| Cargo.toml, `.gitignore`, hxrt copy, support crates, extra Rust sources | `onCompileEnd` RC:2997-3127, `emitRuntimeCrate` RC:4289, support files RC:3015-3018 | not per-module; built from registries (`CargoMetaRegistry`, `supportCratePublication`) each request |

The print-time passes read only build settings from the context
(`context.build`, `context.profile`, `context.currentModuleLabel`,
`context.diagnosticPos`) and write only counters. So transform + print of one
module is a pure function of its Rust AST and the build settings, plus the one
`metal-island(module)` fact. That is what makes a per-module text cache possible.

## 2. Step 8: the facts interface and the read log

### 2.1 Shape

Two new files under `src/reflaxe/rust/facts/`.

```haxe
/** Names of the whole-program questions lowering may ask. One spelling, used in logs and tests. */
enum abstract FactQuery(String) to String {
	var ClassHasSubclass = "class-has-subclass";       // key: classKey            answer: "0" | "1"
	var CrateVisibleField = "crate-visible-field";     // key: classKey#field      answer: "0" | "1"
	var StructKind = "struct-kind";                    // key: classKey            answer: none|explicit|copy|clone
	var DynamicFieldName = "dynamic-field-name";       // key: field name          answer: "0" | "1"
	var AnyDynamicFieldName = "any-dynamic-field-name";// key: ""                  answer: "0" | "1"
	var ObjectTarget = "object-target";                // key: class key           answer: "0" | "1"
	var EnumHoldsNull = "enum-holds-null";             // key: enum key            answer: "0" | "1"
	var KeptClass = "kept-class";                      // key: class key           answer: "0" | "1"
	var ChildModules = "child-modules";                // key: parent segments     answer: sorted names joined by ","
	// second PR:
	var StoredField = "stored-field";                  // key: classKey::field
	var OverriderBounds = "overrider-bounds";          // key: classKey.method/arity   answer: printed bounds
	var MetalIsland = "metal-island";                  // key: module label
	var SavedCrossing = "saved-crossing";              // key: baseKey#ordinal         answer: decision canonical key
	var OwnedLocalArray = "owned-local-array";         // key: array key               answer: decision key | "none"
	var ProgramHasStructs = "program-has-structs";
	var MainClass = "main-class";
}

/** Passive recorder. Static, because RustStructPolicy and the representation analyzers are static. */
class FactReadLog {
	public static var enabled(default, null):Bool = false;
	public static function reset(enabled:Bool):Void;
	/** Start recording for one compilation unit, for example "class:pack.Name" or "enum:pack.Name". */
	public static function beginUnit(unitId:String):Void;
	public static function endUnit():Void;
	/** Called by every fact query, after the answer is known, including on a cache hit. */
	public static inline function record(query:FactQuery, key:String, answer:String):Void {
		if (enabled) recordEnabled(query, key, answer);
	}
	/** Memo helper, section 2.4. */
	public static function memo<T>(cache:Map<String, FactMemoEntry<T>>, key:String, compute:() -> T):T;
	/** Sorted lines "unit\tquery\tkey\tanswer". */
	public static function dump():String;
}

/** Owns the per-request indexes and answers the questions. Constructed in onCompileStart. */
class ProgramFacts {
	public function new(modules:ProgramModules, ...);
	public function classHasSubclass(cls:ClassType):Bool;
	public function crateVisibleField(owner:ClassType, field:ClassField):Bool;
	public function dynamicFieldNameUsed(name:String):Bool;
	public function anyDynamicFieldName():Bool;
	public function childModules(parentSegments:Array<String>):Array<Array<String>>;
	...
}

/** The one place that calls Context.getAllModuleTypes(). */
class ProgramModules {
	/** Haxe's list, reversed under -D reflaxe_rust_reverse_module_order. Cached for the request. */
	public static function all():Array<ModuleType>;
}
```

Design choices, and why:

- **Queries take typed arguments, the log stores strings.** Call sites keep
  passing `ClassType`/`ClassField`; the facade derives the detached key
  (`classKey`, `haxeCrateVisibleFieldKey` RC:6233). The log never holds a typed
  value, so it can be persisted in step 10 unchanged.
- **The existing methods stay and delegate.** `classHasSubclasses` RC:22130,
  `needsCrateVisibility` RC:6337, `dynamicFieldAccessNames` RC:7321 keep their
  names and signatures and become one-line calls into `ProgramFacts`. The 17 +
  41 + 8 call sites are not touched. This is what keeps the first PR small and
  byte-identical by construction.
- **Record at the outermost query, after any cache.** The tap is at the public
  question, not where the index is built. A second class asking the same
  question must get its own log entry even though the index already exists.
- **One entry per (unit, query, key).** Recording the same question twice in one
  unit stores it once. If the second answer differs from the first, throw an
  internal compiler error: an answer that changes during lowering is exactly the
  bug class this work must exclude (lazy indexes built half-way, an oracle that
  changes after `installValueStructInference`). This check is cheap and is
  useful on its own.
- **Static recorder.** `RustStructPolicy` is static and is called from
  analyzers that have no compiler instance. A static sink avoids threading a
  parameter through about 60 call sites. The macro interpreter re-runs static
  initializers each request, and `RustCompiler.new` (RC:1470-1479) already
  resets the other statics; add `FactReadLog.reset(...)` there.

### 2.2 How lowering is routed through it

- `onCompileStart` (RC:2614): construct `ProgramFacts`; replace the reset lines
  for `classHasSubclass` (RC:2654) and `haxeCrateVisibleFieldKeys` (RC:2639,
  2717) with handing those maps to it.
- `compileClassImplTimed` RC:4330 and `compileEnumImplTimed` RC:4924 (and the
  typedef/abstract hooks RC:4993, 4999): `FactReadLog.beginUnit(...)` after the
  `shouldEmit...` early return, `endUnit()` before the return. Use a
  `try`/rethrow as `withSavedCrossingReplay` RC:2197 does, so a failed class
  cannot leave a unit open.
- `RustOutputIterator.next` (`RustOutputIterator.hx:35`): reopen the same unit
  around transform + print, because `MetalRestrictionsPass` reads the metal
  island fact there.
- The ~20 `Context.getAllModuleTypes()` calls: replace with
  `ProgramModules.all()`. This is mechanical and gives Beads note (a) its fix:
  the reversal define now also reverses what the scans see.

### 2.3 What the read log records

Per unit, a set of `(query, key, answer)` triples, and nothing else. Not
recorded on purpose:

- forward reads of a dependency's declaration (covered by re-typing);
- build settings (one digest per cache, step 10);
- questions asked outside any unit (start-of-compile analyses, end-of-compile
  output). Those belong to step 9's per-module summaries, which get their own
  units (`analysis:<module>`) with the same recorder.

Debug output: `-D reflaxe_rust_facts_log` writes `facts_read_log.txt` next to
the other opt-in reports (`emitValueStructInferenceReport` RC:2529 is the
pattern). One line per triple, tab-separated, sorted by unit, query, key. No
absolute paths: keys are class keys and module labels. Without the define,
`enabled` is false and every tap is one Bool test.

### 2.4 The hard part: reads hidden by caches

Several caches are shared between classes and are filled by whichever class asks
first:

- `rustTypeByCacheKey` RC:25581 (`toRustType` RC:25560),
- `representationDecisionByTypeKey` RC:2152,
- `classTraitMethodSlots` RC:343,
- `physicalVarFieldCache` RC:513,
- `RepresentationTypeAnalyzer.declarationKinds` and `decisionsByInput`
  (`analyze/RepresentationTypeAnalyzer.hx:905, 911`).

If class B converts type `Foo` first, B's log gets `class-has-subclass(Foo)`.
Class C then hits the cache and its log gets nothing, although C's text depends
on that answer just as much. A log with that hole would make step 10 unsound.

Mechanism: **memo frames**. `FactReadLog.memo(cache, key, compute)` pushes a
frame, runs `compute`, pops the frame, stores the frame's triples next to the
value, and adds them to the enclosing frame (the unit, or an outer memo). On a
hit it adds the stored triples to the enclosing frame. Cost on a hit is one
array append of a usually empty or one-element list. Each of the caches above is
converted to this helper, one at a time, in the second PR. When logging is off,
`memo` is the plain lookup it is today.

How we know no cache was missed: **the read log must not depend on lowering
order.** Under `-D reflaxe_rust_reverse_module_order` a different class is first
at every shared cache. If any cache hides reads, some unit's log differs between
the two orders. So the step-7 test, extended to compare `facts_read_log.txt`,
is a direct detector for this bug class. That is the central test of step 8.

### 2.5 Staying byte-identical

- The recorder never returns a value to lowering; it cannot change a decision.
- The first PR moves no decision logic except the two index builders, moved
  verbatim.
- `ProgramModules.all()` returns Haxe's order unless the reversal define is set.
- Evidence: the existing snapshot suite (183 cases) with the define off, and the
  14-fixture order test with it on.

### 2.6 First PR (8a): small, useful on its own

Scope:

1. `FactQuery`, `FactReadLog` (units, dedupe, the changed-answer check, dump;
   no memo frames yet), `ProgramModules.all()`.
2. `ProgramFacts` with five questions: `class-has-subclass`,
   `crate-visible-field`, `dynamic-field-name`, `any-dynamic-field-name`,
   `child-modules`. Existing methods delegate.
3. Replace the direct `Context.getAllModuleTypes()` calls with
   `ProgramModules.all()`.
4. `-D reflaxe_rust_facts_log`.

Tests:

- `test/scripts/facts-read-log.test.js`, new. A three-file fixture: `Base`,
  `Child extends Base` in another module, `Other` that reads a private field of
  `Base` through `@:access`. Assert exact log lines, for example
  `class:Base  class-has-subclass  Base  1` and
  `class:Base  crate-visible-field  Base#secret  1`. Then compile the same
  fixture without `Child` and assert that `Base.rs` changed **and** that
  `class:Base`'s log changed. This is the "new subclass elsewhere" case from the
  Beads description, shown end to end with cold compiles only.
- Snapshot suite unchanged with the define off.
- Extend `module-order-independence.test.js` to run with the log on and compare
  the log in both orders. In 8a this comparison is **expected to fail** for
  fixtures where the type cache hides `class-has-subclass`. Land it as a
  recorded list of failing fixtures (or restricted to the five questions on
  fixtures where it passes), and make it strict in 8b. I would not hide this:
  the failing list is the work list for 8b.

Why this is useful alone: it gives one audited list of whole-program
questions, the changed-answer check, one module-list provider that the reversal
define covers, and a tool that answers "why did this file change" for five
common causes.

## 3. Step 9: making representation analysis per-module

`collectRepresentationSnapshotWithInference` RC:2484 calls
`RepresentationDecisionAnalyzer.collectSnapshot`
(`analyze/RepresentationDecisionAnalyzer.hx:78`) over all user modules and loops
when an inferred struct crosses into Dynamic.

### 3.1 What in `collectSnapshot` is per-module

The module loop (`:1015-1052`) already calls `scanFields(modulePath, ...)` once
per class, abstract implementation, or enum. Almost all the time is in there:

- `scanFields` `:953`, `scanExpr` `:529`, `addType` `:200`, `addCrossing` `:285`,
  `addAnchoredCrossing` `:431`, `addImplicitResultCrossing` `:507`;
- `collectOwnedLocalArrays` `:150` (runs `LocalArrayOwnershipAnalyzer.analyze`
  per method body).

Every origin, subject id, and crossing base key these produce starts with the
module path (`subject = modulePath + "#" + label + "@" + ...` `:234, :309, :440`;
`baseKeyFor` includes `origin.modulePath`). So a module's decisions and
crossings are a function of that module's typed code plus the oracle answers
below. All saved value types (`RustRepresentationDecision`,
`RustSavedRepresentationCrossing`, `RustDecisionOrigin`, `TypedExprReplayFamily`)
hold only strings, numbers, and enum values: I found no `Position`, `Type`, or
`TypedExpr` field in `RepresentationPlan.hx` or
`RepresentationAnalysisSnapshot.hx`.

### 3.2 What crosses modules

Inputs read from elsewhere (become logged fact reads of unit
`analysis:<module>`):

1. `classHasSubclasses` oracle, passed into every `RepresentationTypeAnalyzer`
   call (`classify`, `tryDecide`, `tryDecideCrossing`, ...).
2. `RustStructPolicy` answers: `mentionsStructValue`, `mentionedStructClasses`,
   `isExplicitRustStruct` in `rejectStructDynamicCrossing` `:267`, and inside
   the type analyzer.
3. `RustStructMutation` `:148` (does a struct method mutate): reads the struct
   class's method bodies. Forward read; no log entry.
4. Callee default expressions and constructor data (`:664-676`, `:776-783`).
   Forward reads.

State shared across the module loop (becomes the merge step):

| State (`collectSnapshot`) | Why it is shared | Merge rule |
|---|---|---|
| `seen` + `out` `:81, 85` | de-duplicate decisions by canonical key | union by key, then the existing sort `:1070` |
| `seenCoverage` + `coverage` `:91` | de-duplicate coverage facts | union by key |
| `crossings` `:82` | one list | concatenate; `RustSavedCrossingTracker` and the snapshot already sort (`RepresentationAnalysisSnapshot.hx:287, 593`) |
| `nextCrossingOrdinal` `:90` | action numbers per base key | per-module, because the base key contains the module path. Exception: the next row |
| `seenReplayDefinitions` `:86` (`beginReplayedDefinition` `:409`) | a default-argument or constructor-default expression is analyzed once, when the **first caller anywhere** omits it, and its crossings are filed under the **callee's** module (`definitionModulePath` `:693, :789, :827`) | each caller's summary stores "definition contribution" records keyed by family id + definition origin; merge keeps one per key. Two callers must produce identical records (same expression); assert it |
| `arrayDeclarationKeyCounts` `:94` | an owned-array key is file + bytes + local name **without** the module path (`keyFor` `RepresentationAnalysisSnapshot.hx:514`), so inlined copies of one declaration in several modules collide on purpose, and any collision disqualifies the whole group (`savedOwnedLocalArrays` `:181`) | each summary stores its candidates and its per-key declaration counts; merge sums counts and applies the group exclusion |
| `crossingByExpression`, `contextualFunctionReturnByExpression` `:84, 87` | keyed by expression object identity | per-module except for shared default expressions, handled by the contribution rule |
| `savedValueStructs` `:1054-1069` | built from the inference result | built at merge from the inference result |
| `onInferredStructCrossing` callback + the loop at RC:2484-2509 | a crossing found in any module can demote an inferred struct, then everything is re-analyzed | each summary records the "late rejection" requests it raised. Merge collects them, updates the inferred set, and re-runs only the modules whose logged `struct-kind` answers changed |

**Uncertain:** that the action numbers of a default expression's crossings come
only from the replayed-definition scan, and never mix with numbers given by the
callee's own body scan. I believe so because `scanFields` scans `field.expr()`
and default expressions are reached only through the call-site path, but I did
not trace every path. The `incremental_check` and a fixture with a Dynamic-typed
default used from two modules should settle it.

### 3.3 Proposed shape

```haxe
/** Plain data. Everything a module contributes to the representation snapshot. */
typedef RepresentationModuleSummary = {
	decisions:Array<RustRepresentationDecision>,
	crossings:Array<RustSavedRepresentationCrossing>,
	coverage:Array<RustRuntimeRequirementCoverage>,
	ownedArrayCandidates:Array<OwnedArrayCandidate>,   // key, origin, name, mutated, movedOut, group
	arrayDeclarationCounts:Map<String, Int>,
	definitionContributions:Array<{key:String, crossings:..., decisions:...}>,
	lateStructRejections:Array<{classKey:String, file:String, start:Int, end:Int}>,
	diagnostics:Array<SavedDiagnostic>,                // errors raised inside the scan
	reads:Array<FactTriple>                            // from FactReadLog, unit "analysis:<module>"
}
class RepresentationDecisionAnalyzer {
	public static function collectModule(moduleType, ...):RepresentationModuleSummary;
	public static function merge(summaries:Array<RepresentationModuleSummary>, inferred...):RustRepresentationAnalysisSnapshot;
	// collectSnapshot = merge(map(collectModule))  -- kept as the reference implementation for the check
}
```

A summary is reused in a later request when its module was not re-typed and its
`reads` replay to the same answers. That is the same rule as the output cache,
so step 9 and step 10 share one validity check.

### 3.4 The same treatment is needed for the other start-up passes

Representation analysis is the largest item, but a warm request under 1 s needs
every body walk gone. Each of these is a whole-program walk today:

| Pass | Anchor | Cold cost | Summary content |
|---|---|---|---|
| Crate-visible field keys | RC:6260 | 0.27 s | the set of `owner#field` keys this class's bodies access; merge = union. Note it also scans inherited bodies as the child (RC:6321-6328): forward read |
| Struct contracts and value-struct inference | `enforceRustStructContracts` RC:2417, `inferValueStructs` RC:2451, `RustStructValidator.infer` | 0.37 s | per module: the disqualifying uses it contains (class key, rule, position) and field types; merge = the existing fixed point over summaries. **Uncertain:** I did not read the 2,731-line validator; whether its walk separates this cleanly is the largest unknown in step 9 |
| Borrow-region contracts | `enforceBorrowRegionContracts` RC:2589 | 0.19 s | diagnostics only; per-module if it reads no cross-module state (not checked) |
| Dynamic use scan | `scanEmittedBodiesForDynamicUse` RC:7328 | not in the table (lazy) | per class: names used, registry call seen; merge = union / or |
| `@:rustTest` collection | RC:6489 | small | per class: its test specs |
| Subclass index | RC:22112 | small | per class: its ancestor keys; needs no body walk already |
| Metal island / viability / send-sync / profile contracts | RC:2785, 3232, 2397, 1590 | part of the 0.5 s end phase | diagnostics and reports; per-module where possible, otherwise keep running them (they are not in the lowering path) |

### 3.5 Step 9c design: keeping unit summaries between requests

Status: done (haxe_rust-cddt.17). Written after step 9a, against `claude/analysis-split`, and revised after
Fable's review; the results are at the end of this section. Goal: on a warm
request, representation analysis scans only the units whose saved summary no longer holds, and `merge`
runs over all summaries as in 9a. On codex-hxrust that should take the analysis from about 2.5 s to the
cost of the edited units plus the merge.

**Shape.** `incremental/AnalysisCache` keeps `@:persistent` saved summaries by unit key
(`class:<module>|<path>`, `enum:<module>|<path>`): the unit's typing token, the reads its scan made, and
the `RepresentationUnitSummary` with its definition summaries. It is on under the same defines as
`UnitCache` (`reflaxe_rust_incremental`, `reflaxe_rust_incremental_check`) and is emptied by the same
build key. A summary holds instances of compiler classes (decisions, crossings, replay families with
only an id), not only strings and maps as `UnitCache` entries do; the build key's compiler fingerprint
empties the cache before an entry made by other compiler code could be read. No Haxe `Type` or
`TypedExpr` is kept.

**When a saved summary is used instead of scanning** (in `collectUnitSummaries`, split mode):

1. The unit's class or enum carries the token the summary was saved with (`UnitCache.markOf`). Haxe types
   a module again when a module it depends on changes, so this also covers what the scan reads from other
   classes' code: default expressions, constructor defaults, static constant initializers, inlined
   bodies, supertypes, typedefs and abstracts all come from modules the unit's module depends on. A
   definition's summary also depends on the call site's argument type (`defaultType`), which is the
   unit's own code. Abstract implementation classes and `@:generic` instances are built by Haxe without
   the build hook and carry no token; they are always scanned, and the code asserts that a class of kind
   `KAbstractImpl` or `KGenericInstance` is never reused rather than relying on the missing token.
2. Every read the scan recorded gets the same answer now (`RustCompiler.answerFact`). The scan runs inside
   read-log unit `analysis:<unit key>`. Its questions: `class-has-subclass` (the oracle records it),
   `struct-kind` (`RustStructPolicy`), `struct-mutating` (`RustStructMutation`), the framed
   `declaration-kind` cache, and `shape`, which the scan does not record yet and must:
   - Dead-code elimination changes a class's member list without typing it again. Under `-dce full`, when
     another module stops calling `U.helper()`, `U` keeps its token but loses `helper`, and a saved
     summary would keep `helper`'s actions. The scan records `ClassShape.record(owner)` for its own unit
     before walking its fields, and at every read of another class's member list: the constant-name
     `Reflect.field`/`setField`/`hasField` lookups (`reflectedVariableField`).
   - `RepresentationTypeAnalyzer` runs `sourceKind` and logs its reads before looking up a decision.
     The subject selects the last decision in either `decisionsByInput` or `explicitlyNullableDecisions`
     based on the input's `Null` wrapper. Reuse also requires the same kind, boundary, module, file and
     byte range. Comparing these separately keeps a pipe in a subject or path from changing the key's
     meaning. A mismatch runs the planner again. Both maps reset with the subclass index.
   - `RustStructPolicy`'s explicit-struct paths mirror the class's own metadata. `nullableStringCompat`
     comes from the defines.
3. The scan raised no late struct rejection (`onInferredStructCrossing`) in this pass. That callback is a
   side effect a saved summary cannot repeat.

**Saving.** Two levels, as `UnitCache` has: a map for this request, which the inference loop's later
passes read, and the `@:persistent` map, written only when the output is complete
(`onOutputComplete`). A request that fails keeps the previous saved summaries. After a late rejection
(`collectRepresentationSnapshotWithInference`), the next pass asks the reads again, and the units that
read the demoted class's `struct-kind`, or that raised the rejection in the previous pass, are scanned
again. The last pass's summaries and reads are saved. In the next request inference accepts the class
again, so those units' `struct-kind` reads differ, and they are scanned twice per request; no program is
known to reach a late rejection (see 9a).

**Read log.** A reused unit's `analysis:<unit>` rows are adopted into this request's log
(`FactReadLog.adopt`), so the log equals a cold compile's. Lowering's own reads do not change: the
analysis fills the framed `declaration-kind` cache in fewer units, and lowering logs the same rows from a
cold cache; the module-order test runs once with reuse to confirm it.

**Check mode.** Under `reflaxe_rust_incremental_check` every unit is scanned. When its saved summary held,
the fresh summary must equal the saved one in a full description: decisions, crossings, coverage, array
bodies, anchored keys, the definition summaries in order, and the reads. The snapshot merged from the
summaries that would have been reused must also equal the snapshot merged from all fresh scans
(`describeSnapshot`). A difference stops the build with an internal compiler error. The output always
comes from fresh scans.

**What else stays the same.** Lowering reads the snapshot through `representation-digest` per module,
so a unit lowered in a warm request still logs what it depends on. Value-struct decisions are rebuilt
from this request's inference. The scan reports problems only through `Context.error`, which stops the
build, and raises no warnings.

**Known gaps shared with `UnitCache`** (not solved here): a build macro that reads files or types without
registering a dependency, and a newly created `import.hx` or shadowing module, can change what a module
means without Haxe typing it again.

**Tests.**

- `incremental-explain`: every edit step with the check, and with reuse. In reuse mode the tree must
  equal a cold compile (already asserted), now with summaries reused. The log (`-D
  reflaxe_rust_incremental_log`) gains one `analysis:<unit>` line per unit: `reused`, or why it was
  scanned.
- The edit "add a subclass in another module" must scan again the units that asked `class-has-subclass`
  about the base class, though Haxe did not type them again. A new edit under `-dce full` removes the
  last call of another class's method; only `shape` explains the rescan.
- The module-order test also compares the `analysis:` read-log units, once without and once with reuse.
- Measurement: codex-hxrust warm request after a comment edit of the main module, representation
  analysis time before and after.

**Results.**

- `incremental-explain` passes every edit step in both modes. In reuse mode the warm tree, read log
  included, equals a cold compile. Typically 17 to 20 of 21 to 23 summaries hold per step.
- Rescans that only a read explains, with every other read of the unit unchanged (asserted per step):
  - `shape` after dead-code elimination: `Problem` when its std base class `haxe.Exception` loses
    `details`, and `Names` when it loses `fooBar`. Haxe typed neither class again.
  - `struct-kind`: `Point` and `Holder`, when storing a `Point` in a `Dynamic` demotes it.
- The order test needs no server: it compiles cold in both orders and compares `facts_read_log.txt`, which
  now holds the `analysis:` rows. `incremental-explain` covers the read log under reuse.
- codex-hxrust, a warm request after a comment edit of the main module (CPU seconds, measured while
  another harness ran):
  - representation analysis drops from 3.7 s on the first request to 0.8 to 0.9 s;
  - 19 of 20 summaries are reused; the main class is scanned again.
  - Without the incremental define, warm requests take 4.0 to 4.7 s.
- No program is known to reach a late struct rejection. A test-only define,
  `reflaxe_rust_force_late_struct_rejection=incr.Coord`, makes `Coord`'s own scan reject it, so
  `incremental-explain` drives the second inference pass in both modes over two requests:
  - `Coord` and `CoordUser` are scanned again in the second pass;
  - the other units use the summaries their first pass staged;
  - in the second request, 20 of 25 summaries saved by the first request hold;
  - both requests write what a cold compile with the same define writes.
- Cost of a late rejection: such a program scans the rejecting unit, and the units that read the rejected
  class's `struct-kind`, twice on every request (once per pass). The next request accepts the class
  again before the rejection repeats.

### 3.6 Step 9b design: the other start-up passes

Written after step 9c (haxe_rust-cddt.18). A Plan subagent wrote the draft by reading only, and Fable
reviewed it ("go with changes"). The rules are those of 9c: a unit's saved summary is used when its
class carries the same typing mark, every read it recorded gets the same answer, and it raised no side
effect a summary cannot repeat. Each slice is byte-identical and is checked against the old
whole-program code by one test-only define, `reflaxe_rust_startup_split_check`. Reuse uses the existing
`reflaxe_rust_incremental` define and its check; there is no new opt-in define.

**Measured on a warm codex-hxrust request** (CPU seconds, comment edit of the main module, 9c reuse on):

| Pass | Time |
|---|---|
| Value-struct inference: body walk (`RustStructValidator.checkClassBodies`) | 0.55 s (0.33-0.40 s after 9b-0) |
| Value-struct inference: signatures, library classes, enums, abstracts, candidates | 0.05 s together |
| Explicit struct validation (`RustStructValidator.validate`) | 0.07 s |
| Dynamic-use scan (`scanEmittedBodiesForDynamicUse`, run by inference, not lazily; mark "dynamic field-name scan") | 0.13 s |
| Crate-visible field keys | 0.44 s |
| Borrow-region contracts | 0.14 s |
| After-typing capture (`SupportCrateRequestPlanner.build` per module type) | 0.3-0.7 s |

**Value-struct inference.** Only the body walk is split; candidate selection, the signature, library,
enum and abstract walks and the fixed point (`rejectFieldTypeChanges`, `rejectLate`) stay
whole-program, as they cost little once fed.
- Split: each user class's body walk runs against a layer over the run after the signature walks, with
  the candidate set S installed. The layer reads the run's candidates and rejections through and keeps
  only its own, so making it copies nothing; an earlier copy of the whole run per class made the cold
  walk cost classes x candidates (4.1 s instead of 0.5 s for 1,500 struct classes). It journals every `reject` and
  `rejectAllOpen`, its guarded indexed writes and its first shrink site. The merge replays the journals
  in today's class order, then runs `rejectShrinkableIndexedWrites` and `rejectFieldTypeChanges` live.
- Why the replay is exact: the walk reads the run only through `isOpen`, `isCandidate` and
  `remaining()`, and each only rejects more when more classes are open. In inference mode `violate`
  never stops the walk. S stays installed for the whole walk, and class order is the sorted module
  list. `reject` keeps the first reason, so the extra calls a unit makes for classes that an earlier
  unit already rejected change nothing.
- The walk is not per class: the `==` rule rejects every candidate in both operand types when one
  operand is a struct, so a class can be rejected because of another class's membership in S.
- Validator state that builds up across classes is keyed by `TVar` id (`parameterIds`,
  `loopVariableIds`), which Haxe numbers per process. The per-function fields (`currentFunctionBody`,
  `ownedArrayIds`, the write scope) leaked from one class's last method into the next class's field
  initializers; 9b-0 resets them at the start of each class. One `RustStructMutation` instance is
  shared by every unit's validator: its cache is computed under the fixed S.
- Rejections hold a `ClassType` and a `Position`. A saved unit keeps the class key and the position
  as it is (a Haxe position is a plain file and range, valid in later requests of the same server). A
  reused unit takes each class back from the run's candidates: the held `struct-inference-input` answer
  lists them, and a missing one is an internal compiler error that empties the saved results.
- Reads of a saved unit (read-log unit `structs:class:<module>|<path>`):
  - the typing mark (inlined code, callee declarations, struct mutation sets, `@:rustStruct` metadata
    of mentioned types);
  - `shape` of the unit's class, and at every member-list read of another class: `Reflect.field` with a
    constant name, `hasToString`, and `storedFields` of a mentioned struct (`noteMemberListRead`
    records each class once per saved walk);
  - a new question `struct-inference-input`, key `*`: counts and an MD5 digest of the sorted explicit
    keys, candidate keys, the installed set S and the candidates still open when the walks start, the
    last two with `copy` or `clone`. S is not the open set: the enum, library, abstract and signature
    checks reject candidates after S is installed, and the walks still treat those as structs.
  The walks record no `struct-kind` or `struct-mutating` rows: they see S, not the final set, and the
  read log would report a changed answer. A policy flag, `candidateView`, turns those two taps off during
  the walks; lowering a class while it is on is an internal compiler error. `FactReadLog.mute` is
  not used, because it would also drop `shape`.
- A class that dead-code elimination removed is never reused: its saved `shape` read has no answer.
- Any change to the candidate set rescans every class's walk, which is never slower than today.

**Dynamic-use scan.** Per class: the field names used on Dynamic values and a registry-call flag;
merge is union and or, order-free. Reads: `shape` of the class and the typing mark.

**Crate-visible field keys.** Per caller class: the `owner#field` keys it accesses, including the
inherited bodies emission repeats in it; merge is union. Reads: `shape` of the caller with its
ancestors (it decides which inherited bodies are repeated); ancestor bodies are covered by the typing
mark.

**Borrow-region contracts.** Per class: "no error"; the first error in class order stops the build as
today. Reads: `shape` of the class. Worth doing as the first client of the shared cache.

**After-typing capture.** Per module type: the typing mark and its `SupportCrateRequestPlan`, merged
by the existing `merge`. Under `rust_no_hxrt` the no-hxrt operation capture runs there too and is
cached the same way or stays live. Haxe may change cached types and bodies after `onAfterTyping`, so a
warm recompute can differ from the plan saved when the module was typed. A server experiment comes
first: a `@:rustSupportCrate` request in an unedited module over two requests, comparing plans.
Done (9b-5): one cache entry per class and enum, holding the plan or planning failure and, under
`rust_no_hxrt`, the operations; generic instances and abstract implementations are never reused. The
experiment is the incremental check: it recomputes every saved capture on the warm request and stops
if one differs. It held for the support-crate fixture and for all 55 saved captures of a warm codex
request. Typedefs and abstracts carry no typing mark and are captured every request (0.02 s on codex).

**Body decodes.** `TypedFieldBodies` keeps the first decode of each body after `onCompileStart`
begins. The validator, `RustStructMutation.mutatingMethods` and crate-visible's inherited-body walk
decoded bodies themselves; 9b-0 moves them to the shared decode (lowering's shim path keeps its own
copy, because it transforms bodies). Once the start-up passes skip a reused class, its decode moved to
the send-sync analysis at `onCompileEnd`; saving that analysis per class too removed the decode.

**Defaults taken** (the draft listed them as open choices):
- send-sync was to stay whole-program, because making it per unit means saving its request-level
  warnings. It is per class now: a class's findings depend only on its own bodies (spawn calls and the
  types their closures capture) and its own member list (`shape` of the class alone). The capture types
  can be typedefs, abstracts or `Null<T>` declared in other modules, but reaching them through the
  class's typed bodies makes its module depend on theirs, so an edit there changes the typing mark. The
  warnings are still reported every request,
  at the merge, in program order and with the same removal of repeats, so a saved unit has no effect of
  its own;
- std types without a typing mark are rescanned every request, because reusing them would need a new
  validity rule;
- no new opt-in define;
- wider invalidation after a candidate-set change is accepted.

**Slices.**

| Slice | Content | Contract tests |
|---|---|---|
| 9b-0 | sub-marks; shared body decodes; per-class reset of the validator's per-function state | snapshot suite byte-identical; codex phase table before and after |
| 9b-1 | borrow-region split; a generic `incremental/StartupCache` extracted from `AnalysisCache`, with borrow regions as its first client | negative borrow fixtures give the same first diagnostic; `incremental-explain` in both modes; a `-dce full` step that keeps a method again; `borrow:` log lines |
| 9b-2 | validator body-walk split (journal and replay) | split check on every snapshot and codex; fixtures in both module orders: a reason from module B against an earlier one from A, a computed `Type.resolveClass` after an earlier rejection, a guarded indexed write in A with a `pop` in B, a constant `Reflect.field` on another module's class, explicit-struct negatives, the forced late rejection |
| 9b-3 | validator reuse: `struct-inference-input`, `candidateView`, the `shape` helper | an edit of the main class rescans only its `structs:` unit; an edit that changes S rescans every unit with `read changed: struct-inference-input`; a `-dce full` step explained by `shape`; no `struct-kind` rows in `structs:` units |
| 9b-4 | crate-visible keys and the Dynamic-use scan: split, then reuse | split check; inherited-body access from a child in another module; Dynamic names in two modules; a registry call in one module; reuse steps that add and remove a private access |
| 9b-5 | capture reuse, after the server experiment | check mode; `compile-server-rebuild`; a conflicting `@:rustSupportCrate` request added in a second module while the first is reused still fails |

## 4. Step 10 notes that affect the design now

- **Unit of reuse:** one emitted class or enum = one Rust file (two classes
  mapping to one Rust module are rejected, Beads note (c)). Record per unit:
  printed text; the source-map file fragment as text (the writer emits each file
  as an independent JSON object, `RustSourceMap.hx:560-577`, so fragments can be
  joined in name order without re-resolving or re-hashing); output dir and file
  stem; the effects of section 1.2 as plain data (used module paths, consumed
  crossing keys and replay counts, used owned arrays, emitted value struct,
  generated crossing facts, optimizer counters, raw-fallback count, warnings as
  message + file + byte range); the read log.
- **The main class is always regenerated.** It holds the `mod` list, the
  registries, test wrappers, and scaffolding (RC:4526-4597, 4840-4904), and it
  depends on most of the program, so it is re-typed by almost any edit anyway.
- **A hit must skip Reflaxe's preparation too.** `setupModule`
  (`BaseCompiler.hx:647`) runs `TypeUsageTracker` on every module and
  `transpileClass` (`ReflectCompiler.hx:513`) builds field data and runs the
  expression preprocessors before `compileClass`. Both are overridable from
  `RustCompiler` (`setupModule`, `shouldGenerateClass` `BaseCompiler.hx:321`)
  without patching the vendored tree. The output iterator then yields the cached
  text for that unit.
- **`_GeneratedFiles.json`:** every reused file must still pass through
  `saveFile`/`recordOutputFile`, or `deleteOldOutputFiles` removes it. Do not
  turn Reflaxe's own `isCachedRebuild` path back on.
- **`-D reflaxe_rust_incremental_check`:** run the full path into a second set
  of in-memory outputs, then compare every file's bytes, the source map, the
  effect ledger, and the list of diagnostics.
- **Persistence:** the cache lives in `@:persistent` statics holding strings,
  numbers, and arrays/maps of them. The saved analysis values are detached, but
  they are class instances. **Uncertain** whether instances of macro-side
  classes are acceptable under the "plain data" rule; if not, they need a string
  encoding, and decoding tens of thousands of decisions per request would cost
  real time. The reports are their only whole-list consumer, so pre-rendering
  report lines per module avoids the decode.

## 4a. Step 10a design

Written by a Fable design review on 2026-12-09 against the finished step-8d stack, with measurements of
warm requests. It refines section 4. Line anchors were taken on branch `claude/effect-ledger-warnings`
and drift as the code changes. PR 1 of its order is haxe_rust-cddt.12, PR 2 is haxe_rust-cddt.6, PR 3
is haxe_rust-cddt.13 and PR 4 is haxe_rust-cddt.14.

Anchors are `file:line` in worktree `wt-ledger4` (branch `claude/effect-ledger-warnings`).
`RC` = `src/reflaxe/rust/RustCompiler.hx`. "Unit" = one lowered class or enum.

### 4a.1. Order: 10a before step 9

#### How I measured

- Private real Haxe 4.3.7 server (not the lix shim) on port 7410, `-D reflaxe_rust_phase_times`.
- The server drops `Sys.stderr`, so a shadow copy of `CompilePhaseTimes` on a later class path wrote
  the report to a file (millisecond digits). No worktree was edited.
- Phase shares are `Sys.cpuTime` differences between the existing marks (RC:1477, 2641, 4365, 3017,
  2636, 7916). Request totals are retired instructions of the server process (`proc_pid_rusage`).
- Edit = insert one statement in a function body, then change its number. Numbers below are the
  second edit (pure body edit). A full harness was running elsewhere; CPU shares moved by about 5 %
  between requests, instruction totals by about 2 %.

#### Result (warm request after a one-body edit of the main module)

| Phase | codex app-protocol harness (25 units, 16,100 Rust lines) | `examples/chat_loopback` (43 units) |
|---|---|---|
| Whole request | 6.65 CPU s, 21.7 G instructions | 1.52 CPU s, 5.0 G |
| Haxe typing | 0.02 s (0.4 %) | 0.01 s (0.6 %) |
| After-typing capture, Haxe filters, Reflaxe type filter | 0.21 s (3 %) | 0.09 s (6 %) |
| Start-up analysis (`onCompileStart`) | 2.32 s (35 %) | 0.55 s (36 %) |
| Lowering (`compileClassImpl` + `compileEnumImpl`) | 2.56 s (38 %) | 0.55 s (36 %) |
| Reflaxe preparation (loop time minus lowering; step 10b) | 0.23 s (3 %) | 0.06 s (4 %) |
| `onCompileEnd` | 0.34 s (5 %) | 0.07 s (4 %) |
| Transform, print, source map, write | 0.97 s (15 %) | 0.20 s (13 %) |

Inside codex start-up: representation analysis 1.47 s, value-struct inference 0.49 s, crate-visible
keys 0.23 s, borrow regions 0.09 s.

#### Recommendation

Do 10a first.

- It removes the larger share: lowering plus printing is 53 % (codex) and 49 % (chat); start-up
  analysis is 35 %.
- Its inputs exist (read log, ledger, per-file source map). Step 9 still needs the 9a/9b splits, and the
  struct validator split is marked uncertain in the plan (section 3.4).
- 9c uses the same validity rule and cache (plan 3.3), so 10a builds what 9c needs.
- Turning on the read log costs nothing measurable (codex: 21.5 G with the log, 21.7 G without; 861
  rows to replay).

Neither step reaches 1 s alone. Estimate for the codex main edit, assuming cost follows Rust lines
(`main.rs` is 8 %): after 10a about 3.4 s; after 10a and 9 about 1.1 s; 10b, `onCompileEnd` and the
after-typing capture (0.8 s together) then decide the target. This is an estimate, not a measurement.

#### A limit that both steps share

Haxe re-types every module that depends on an edited module. A body edit in
`codexhx/protocol/json/CodexJson.hx` re-typed 11 of 25 units, including `AppProtocol`, which is 85 % of
the Rust lines. 10a would save under 10 % on that request, and step 9c no more. In chat, edits re-typed
1 to 4 of 43 units. The first edit of the codex main module (it added a `trace` call) re-typed 23
units; I did not find why. Reuse for re-typed but unchanged dependents needs a content signal and is
outside 10a (section 4, risk 1).

### 4a.2. Design

#### 2.1 Cache

New `reflaxe.rust.incremental.UnitCache`, one `@:persistent static var entries:Map<String, CachedUnit>`,
as `RustSourceMap.previousDigests` (`RustSourceMap.hx:523`) and `RetypedLog.seenByHook`
(`facts/RetypedLog.hx:45`) already do. Strings, numbers, arrays and maps only:

```haxe
typedef CachedUnit = {
  outputDir:String, outputStem:String,      // for setOutputFileDir/Name
  text:String,                              // the printed file
  effects:UnitEffects,                      // facts/EffectLedger.hx:63
  reads:Map<String, String>                 // "query\tkey" -> answer, from FactReadLog
}
```

A second persistent string, `buildKey`: compiler version, output folder, main class, sorted defines and
class paths. A different key empties the cache.

#### 2.2 Validity rule

A unit is reused when all of these hold:

1. It has an entry. The build hook that `RetypedLog` installs (`RetypedLog.hx:47-71`) is always on
   with 10a and **removes the entry of every type it sees**. A request that fails after typing
   therefore cannot leave a stale entry for the next one, and display requests are safe.
2. The hook has seen the type in this server's lifetime (`seenByHook`). Not-tracked types (`@:generic`
   instances, types loaded before the init macro, for example `haxe.Exception`) get no entry.
3. It is not the main class (`isMainClass`, RC:5110).
4. Every saved read gets the same answer now.
5. Every saved `crossing-use` key names a saved action of this request (`tally.unknownUses` empty for
   that unit alone, `RepresentationAnalysisSnapshot.hx:463-470`), and every saved `owned-array` key is
   in `savedOwnedLocalArrays` (RC:3159).
6. Its file is written by this unit only (the `printed` value exists for its own `output-file`).

Rule 4 needs answers by key, without lowering. New `facts/FactAnswers.answer(query, key):String`
becomes the one place each of the eleven questions is answered; the eleven record sites (RC:5780,
6121, 6477, 8086, 14884, 22280, 22440, `RustBuildContext.hx:57`, `RustStructPolicy.hx:99`) call it.
It resolves class keys through one per-request key-to-class index (risk R8: no `get()` per row).
Normalize `.Name` keys here.

One new question closes the "saved Dynamic crossings" and "owned-array decisions" carry-forwards
without tracing each read: `representation-digest`, key = Haxe module path, answer = digest of that
module's saved decisions, crossings and owned arrays (all carry `origin.modulePath`). A unit records
it for its own module and for the module of every action it consumes. Step 9 will produce the same
digest from the module summary.

#### 2.3 Request flow

1. End of `onCompileStart` (after RC:2845): `UnitCache.plan(types)` walks the list `filterTypes`
   returned (RC:5307), applies the rule, and marks units as reused.
2. For each reused unit, before any unit lowers: `EffectLedger.adopt(unit, effects)` installs the unit
   and adds its counts to the totals; `FactReadLog.adopt(unit, reads)` installs its rows through
   `recordEnabled`, so the changed-answer check still applies and both dumps equal a cold compile's.
   This is the first carry-forward: `enforceNoHxrtEligibility` (RC:1613) reads the totals inside every
   unit.
3. `compileClassImpl` / `compileEnumImpl` (RC:4364, 4971), for a reused unit: open the unit, raise its
   saved warnings through `EffectLedger.warning` (`EffectLedger.hx:196`) with `Context.makePosition`, so
   `once` keys keep first-come order; call `setOutputFileDir/Name`; return an empty `RustFile`. Reflaxe
   then stores it with the live `baseType` (`GenericCompiler.hx:89`), which is the third carry-forward.
4. `RustOutputIterator.next` (`RustOutputIterator.hx:57`): for a reused unit, skip transform and print
   and return `astData.withOutput(cached.text)`. Reflaxe's `saveFile` compares with the file on disk,
   does not rewrite it, and records it (`OutputManager.hx:295-345`), so `_GeneratedFiles.json` and
   stale-file deletion work with no vendor change.
5. Source map: `joinFiles` already reads `EffectLedger.valuesOf(SourceMap)`
   (`RustOutputIterator.hx:83`), which now includes adopted values. Fourth carry-forward: stop keeping
   file bytes in `previousDigests` for cached units; `encodeFile` takes the hash from the cached
   `printed` value when the bytes equal `cached.text`.
6. `validateRepresentationCrossingConsumption` (RC:3156): drop the `tallyDifferences` comparison when
   any unit was reused (R7). Keep `tallyProblems` and `crossUnitUses`.
7. Commit in `onOutputComplete` (RC:7915), only when the request got that far: store an entry for every
   lowered unit that passes rules 2, 3 and 6. An error ends the request before this.
8. `onCompileEnd` stops with an internal error if a planned unit was never reached.

#### 2.4 `-D reflaxe_rust_incremental_check`

Plan as usual, but adopt nothing and lower and print every unit. At commit, for each unit the plan
would have reused, compare fresh with cached: text bytes, `UnitEffects` (counts, values including
`source-map` and `printed`, warnings in order), the read rows and the output file. A difference is an
internal compiler error naming the unit and the first differing row. The request's output is the
fresh one, so the check can never write wrong files.

#### 2.5 Not skipped in 10a

Haxe typing and filters; the after-typing capture (saved per class and enum since 9b-5); all of
`onCompileStart`; Reflaxe's `transpileClass` for every class and its `setupModule` type-usage walk for
every typedef and abstract (10b; the walk for reused classes is skipped since 9b); the typedef and abstract hooks (second carry-forward: they
still run); the main class and crate root; `onCompileEnd`; the disk compare of every file.

Reuse is opt-in (`-D reflaxe_rust_incremental`) until the check has run in CI for a while.

### 4a.3. Test plan (contract first)

- **`facts-read-log.test.js`, `module-order-independence.test.js`**: with the log on, the compiler
  re-asks every recorded row through `FactAnswers.answer` at the end and fails on a difference. All 14
  order fixtures then prove the by-key answers.
- **`incremental-explain.test.js`**: run its 15 edit steps three ways: as today; with the check define
  (must pass every step); with reuse on (tree must equal a cold compile, as today). Add: pinned units
  must be listed as reused (new `incremental_log.txt`: unit, `reused` or the failed rule). New steps:
  - a request that fails with a type error in a dependent, then the fix (rule 1);
  - a warning-raising unit that is reused (warning shown again, once);
  - an edit that changes another module's Dynamic crossing or default argument
    (`representation-digest`);
  - an edit that adds an overrider, and one that removes the last struct (open 8b reads);
  - delete a class (its file goes away; child-modules of the parent change);
  - change a define between requests (cache emptied);
  - two units in one Rust file are never reused.
- **`compile-server-rebuild.test.js`**: same sequence with reuse on; compare the whole tree,
  `effect_ledger.txt`, `facts_read_log.txt`, `rust-source-map.json`, reports and stderr with a cold
  compile after every request. This covers adoption and the iterator, which the check does not run.
- **`effect-ledger.test.js`**: `adopt` plus `dump` equals the dump of a lowered unit; the `forget` kinds
  still reach output through an adopted unit.
- **Performance report**: `compile-time-report.js` gains an instruction count for the warm request and
  a non-main edit target.

### 4a.4. Risks, ranked

1. **Re-typing fan-out caps the gain** (measured above). Not a correctness risk. Follow-up: a
   per-unit digest of the typed input, so a re-typed dependent whose input is unchanged is reused.
   Measure fan-out on the full codex program before promising a number.
2. **Reads not logged yet block reuse** (status notes, 8b "not done yet"): overrider bounds,
   "program has structs", the main class, member-list reads outside the unit's ancestry, and
   `RustStructMutation.mutatingMethods`. Each needs a question or a written proof before reuse is on.
   Saved crossings and owned arrays are covered by `representation-digest`.
3. **The hook is the only re-typed signal.** I believe Haxe runs expression filters only on newly
   typed modules and dead-code elimination on all (from memory of Haxe 4.3; the 1-3 ms of Haxe time
   per warm request agrees). `shape` covers removed fields. Anything else Haxe changes on a cached
   class is invisible; the check define is the detector.
4. **Lowering order.** A reused unit never lowers, so a lowered unit meets state the others did not
   leave. The order test shows each unit's Rust is the same whether another unit lowered before it or
   not, for pairs; replay families of three or more are not proven. The reuse-on tree comparison
   covers it.
5. **R5, per-request numbers in output.** Only the warm-equals-cold comparison sees it.
6. **Reflaxe's own warnings** (`vendor/reflaxe`) are not in the ledger; in 10a preparation still runs,
   so they still appear. This becomes a 10b problem.
7. **Memory**: every file's text and source-map JSON stay in the server (about twice the output size).

#### PR order

1. **Smallest first PR:** `FactAnswers.answer(query, key)` with the record sites routed through it,
   key normalization, and the end-of-compile self-check under `-D reflaxe_rust_facts_log`. No behaviour
   change, no cache.
2. The missing questions of risk 2 plus `representation-digest`, each with an explain step.
3. `UnitCache`, hook eviction, plan, commit, `incremental_log.txt` and the check define. Nothing is
   reused yet, so output cannot be wrong.
4. Reuse behind `-D reflaxe_rust_incremental` (adopt, iterator, source map, tally), with the tree
   comparison on every edit step.

## 5. Risks

R1. **Hidden reads behind caches** (section 2.4). Mitigation: memo frames; the
order-independent-log test; then `incremental_check`.

R2. **Dead-code elimination changes a class that was not re-typed.**
`markFrameworkStdForDce` RC:5184 marks framework std classes `@:dce`, and those
classes are emitted (`shouldEmitClass` RC:5128-5131). If a user edit removes the
last call to a std method, Haxe removes that field, and the std class's Rust
changes although the std module was not re-typed. `-dce full` does the same to
user classes. **Uncertain:** I did not check in Haxe's source how field removal
interacts with cached modules (I believe the server restores class state and
re-runs the filters each request, but that is from memory). Mitigation that
does not depend on the answer: add a per-unit `shape` entry to the read log, a
digest of the class's current field names, static names, constructor presence,
and kept status, computed from the live declaration each request. It costs one
pass over field lists and turns DCE into an ordinary replayed fact. Test: an
edit sequence that removes the last use of a framework std method.

R3. **Reverse reads I did not find.** The inventory came from reading the named
index fields and the `getAllModuleTypes` callers, not from tracing all 26,500
lines. A read that goes through `classRef.get()` on a class that is not a Haxe
dependency of the current module would be missed. Mitigation: the edit-sequence
test in 8b (every changed file must be either re-typed or have a changed log).

R4. **The re-typed signal's granularity.** The probe covered classes and enums.
**Uncertain** for typedef-only modules and abstracts (a global `@:build` runs on
the abstract's implementation class; a typedef has none). A typedef edit should
re-type its users, which is enough, but add a fixture.

R5. **Output that depends on per-request numbers.** Local variable ids
(`TVar.id`) and anything from a global counter differ between a cold request and
a warm re-type. If any generated name uses one, the reused text of an unchanged
module stays valid, but a re-typed module could print differently from a cold
compile. Step 7's test cannot see this. `incremental_check` compares within one
request and will not see it either; the existing
`compile-server-rebuild.test.js` (warm tree equals cold tree) does.

R6. **Diagnostics lost on reuse.** Warnings raised during lowering of a reused
module must be replayed from the ledger. Errors stop the build, so a unit that
raised one is never cached. Step 8d-3b records them (`UnitEffects.warnings`);
step 10 must raise a reused unit's warnings through `EffectLedger.warning` at
its place in the walk, so `once` keys still give today's first-come result.

R7. **Crossing consumption is validated program-wide** (RC:3130). Replay
families span modules: a base method body is consumed by the base and replayed
by each subclass, and which emission is "primary" is first-come
(`primaryReplayEmission`, `RepresentationAnalysisSnapshot.hx:346-349`). The
ledger must record primary and replay uses in a form whose merged result does
not depend on which units were reused. Suggestion: record `(saved key, emission
id)` pairs per unit and decide "primary" at merge by smallest emission id.
Step 8d-3a records those pairs, but its tally (`RustSavedCrossingTracker.tally`)
needs no primary: an action used by any emission counts as consumed once and
the other uses as replays. It is compared with the first-come counters on every
build; no fixture has found a difference. Step 10 must drop that comparison
(a reused unit has no live counts) and must treat a recorded use that names no
saved action (`unknownUses`, the unit's source changed) as a reason not to
reuse the unit.

R8. **The 1 s target may need more than these steps.** With full reuse the
request still pays Haxe's own warm typing and filters, `getAllModuleTypes`,
`filterTypes`, `ClassHierarchyTracker` (if enabled), key computation, and replay
of every unit's log. `classRef.get()` costs about 7-10 µs each in the
interpreter (comments at `RustStructPolicy.hx:69` and RC:25598). Replay must
resolve keys through one per-request index and must not call `get()` per triple.
Measure the floor early: a request that does everything except lowering and
printing.

R9. **Scope growth in `RustCompiler.hx`.** Keep `ProgramFacts` the only owner of
whole-program indexes from 8a on, so step 9 can change how an index is built
(from summaries) without touching call sites.

## 6. PR order

| PR | Content | Test |
|---|---|---|
| 8a | `FactQuery`, `FactReadLog` (units, dedupe, changed-answer check, dump), `ProgramModules.all()` replacing direct `getAllModuleTypes`, `ProgramFacts` with five questions, `-D reflaxe_rust_facts_log` | new `facts-read-log.test.js` (exact lines; "remove the subclass" changes both `Base.rs` and `class:Base`'s log); snapshots byte-identical; order test still green for output |
| 8b | memo frames on the five shared caches; `struct-kind` tap in `RustStructPolicy`; remaining questions (stored field, overrider bounds, catch subtypes, metal island, saved crossing, owned array, program-has-structs, main class); per-unit `shape` entry (R2) | order test now also requires identical read logs in both orders on all 14 fixtures |
| 8c | wire the step-6 re-typed hook as a report (`-D reflaxe_rust_retyped_log`); scripted edit sequences on a real server | `incremental-explain.test.js`: after each edit, every file whose bytes changed is re-typed or has a changed log. Edits: body edit, add subclass in another module, add private access from another module, add `d.field` on a Dynamic, add class in a nested package, remove last use of a std method, typedef edit |
| 8d | effect ledger without caching: lowering writes effects per unit, and end-of-compile outputs (used module paths, crossing counts, optimizer counters, source-map fragments, warnings) are rebuilt from the ledger | snapshots byte-identical including `rust-source-map.json` and the report files; ledger dump identical in both orders |
| 9a | `collectModule` + `merge` for representation analysis, no reuse; old `collectSnapshot` kept behind a check define that compares both results | snapshots and representation reports byte-identical; fixtures: Dynamic default used from two modules, inlined array declaration in two modules, inferred struct demoted by a crossing in another module |
| 9b | same split for crate-visible keys, dynamic-use scan, rust tests, struct validation/inference, borrow regions | byte-identical outputs and identical diagnostics on the negative fixtures |
| 9c | keep summaries across requests (`@:persistent`), reuse when not re-typed and reads replay; check define recomputes and compares | edit sequences from 8c with the check on; instruction count of the start-up phase on the codex harness |
| 10a | per-unit output cache + `-D reflaxe_rust_incremental_check`; main always regenerated | edit sequences with the check on in CI; `compile-server-rebuild.test.js` (warm tree equals cold tree) on every step of each sequence |
| 10b | skip Reflaxe preparation for reused units (`setupModule`, `shouldGenerateClass` overrides) | same as 10a, plus the performance gate: warm one-module edit on the codex harness, counted in instructions as in `scripts/ci/compile-time-report.js` |

8a through 8d and 9a/9b change no behaviour and can each be reverted alone.
9c is the first PR where a wrong answer is possible; it and 10a should stay
behind an opt-in define until the edit-sequence suite has run with the check on
for a while.
