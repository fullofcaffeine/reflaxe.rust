# Snapshot tests

Snapshot tests live under `test/snapshot/<case>/`:

- `Main.hx` (and any other `.hx` files) — the Haxe source for the case
- `compile.hxml` — build script (must include `-main <Class>`)
- `intended/` — committed “golden” Rust output
- `out/` — generated on each test run (ignored by git)

## Run all snapshots

```sh
test/run-snapshots.sh
```

This:
- recompiles each case with `haxe compile.hxml -D rust_no_build` (codegen-only; the harness builds via Cargo)
- checks `cargo fmt -- --check`
- checks `cargo build -q`
- diffs `intended/` vs `out/`

## Full harness and artifact cleanup

Run the full local CI harness (snapshots + upstream stdlib sweep + examples):

```sh
npm run test:all
```

The checked product-surface scorecards, example proof levels, and R0-R5 ownership map live in
`docs/testing-surface-scorecards.json`. Validate their generated documentation and negative mutations with:

```sh
npm run guard:testing-surface-scorecards
npm run test:testing-surface-scorecards
```

The scorecard does not skip tests. It keeps portable, representation/metal, runtime, no-hxrt,
diagnostic/source-map, and Cargo/package/platform claims separate. CI uploads an affected-test report,
but the report does not remove any pull-request test.

Run the pinned official Haxe 4.3.7 portable smoke:

```sh
npm run test:official-haxe-portable
```

This smoke uses three reviewed upstream files. Read `docs/official-haxe-portable-qualification.json`
for their exact digests, observation levels, adaptations, and claim limits. After the successful run,
the smoke builds a separate injected-failure variant and requires its exact nonzero exit code.

Run `npm run test:compiler-gc` to check the collector settings reported by fresh
Haxe processes. On POSIX it also checks that a timeout stops a child that outlives
its launcher. Run `npm run test:semantic-command-timeout` to check interruption,
captured output and isolation from unrelated commands.

Run semantic diff suites directly:

```sh
python3 test/run-semantic-diff.py
python3 test/run-semantic-diff.py --suite lanes
npm run test:semantic-diff
npm run test:semantic-diff:lanes
```

Run Tier1 API-surface smoke (generated compile probes + cargo check):

```sh
python3 test/run-tier1-api-surface-smoke.py
npm run test:tier1-api-surface
```

Run upstream stdlib sweeps directly:

```sh
bash test/run-upstream-stdlib-sweep.sh
npm run stdlib:audit:candidates
npm run stdlib:sync:tier2
bash test/run-upstream-stdlib-sweep.sh --tier tier2
npm run guard:stdlib-candidates
npm run guard:stdlib-candidate-gap
```

`bash test/run-upstream-stdlib-sweep.sh --tier tier2` is a blocking CI gate.

Run family std bootstrap + sync verification:

```sh
npm run test:family-stdlib-bootstrap
npm run test:family-stdlib-sync
```

Run semantic-confidence artifact sync / determinism guards:

```sh
npm run docs:sync:evidence
npm run docs:check:evidence
```

By default, `test:all` removes generated snapshot, semantic-diff, and example `out*` folders,
plus harness/perf cache roots under `.cache/` and `test/.cache`, at the end of the run to control disk growth.

- Keep artifacts for debugging:

```sh
npm run test:all:keep
```

- Manual cleanup commands:

```sh
npm run clean:artifacts
npm run clean:artifacts:all
```

The cleanup contract itself is regression-tested by:

```sh
npm run test:clean-artifacts
```

## Update intended outputs

Only do this after you’ve inspected the generated Rust and you’re confident it’s the correct output.

```sh
test/run-snapshots.sh --case class_fields_methods --update
```
