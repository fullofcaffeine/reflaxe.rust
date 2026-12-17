# Local performance checks

Run `npm run test:perf:hxrt` or set `HAXE_BIN="$PWD/node_modules/.bin/haxe"` from the checkout root
when invoking `perf-hxrt-overhead.sh` directly. A system Haxe of the same version can resolve
`-lib reflaxe.rust` to another checkout and miss the Rust standard-library overrides. Check the
scoped `node_modules/.bin/haxelib path reflaxe.rust` before diagnosing unresolved `Sys` calls.

# CI configuration generation

Approved write-job trigger configuration is owned by `writeJobs.triggerConfig`
in `.github/ci-supply-chain-policy.json`. Update that source, then run
`npm run ci:sync-triggers`; do not independently edit its generated workflow
values. Preserve the separate permission, condition, dependency, and exclusive
trigger checks in the supply-chain validator.

The trigger generator rewrites only the `on` mapping of an unindented block-root
workflow. It must reject unsupported YAML layouts before writing any file.
When changing source-range rewrites, test both semantic preservation and exact
surrounding bytes, repeated generation, drift rejection, conflicting approvals,
and unsupported layouts with unchanged inputs.

# Portable Sys failure tests

The portable Sys test checks every file in the generated crate, including
`rust-source-map.json`. When compiler output changes, compare the old and
new crates with the same reviewed lock and an isolated fixture outside
both checkouts. A fixture inside the checkout puts its repository path in
the source map instead of `classpath/Main.hx`.

Review every changed file and repeat generation in a fresh temporary
directory before updating the expected crate digest. The independent
`test/scripts/runtime-e2e-contract.test.js` also checks the digest and
the entire Python runner. Run `npm run test:runtime-e2e-contract` and
`npm run test:portable-sys-failures` to verify both the checks and the
real failure paths.
