# Support-crate publication root reservation: Oracle disposition

Reviewed commit: `246844e1d9214b5a22aea0d224d0e5ed0d633b66`

Oracle request: `orq_20260831T012751Z_4f389eac`

Review decision: `CHANGES REQUESTED`

## Local decision

The Oracle found one high-severity defect. I retained it.

A structured Cargo dependency name was checked only as a Cargo package name.
That grammar accepted `std`, `core`, and other names that generated Rust uses
as built-in path roots. An application could therefore bind a dependency key
such as `std` to a different registry package and redirect generated
`std::...` paths outside the validated compiler boundary.

The review found no other critical, high, or medium defect in the supplied
publication candidate.

## Claim matrix

| Oracle claim | Disposition | Local evidence and result |
| --- | --- | --- |
| `@:rustCargo.name` accepts compiler-owned roots and Rust keywords. | Retained | `CargoMetaRegistry` used only the package-name grammar before rendering the normalized dependency key. A `std` fixture reached the native admission helper before correction. |
| Support-crate registry dependency names have the same gap. | Retained | `SupportCrateRequestPlanner` also used only the package-name grammar for `dependencies[].name`. |
| The generated namespace maps omit implicit Rust roots. | Retained | The root and support maps contained generated and authored Cargo entries, but not `alloc`, `core`, `std`, or `test`. |
| Package selectors must remain separate from dependency-key validation. | Retained | A Cargo `package` field identifies the registry package and keeps the package grammar. Only the Rust-visible dependency key receives the stricter rule. |

## Correction

`CargoNameGrammar` now owns one Rust-visible dependency-key rule. It normalizes
hyphens to underscores, rejects every Rust keyword, and reserves `alloc`,
`core`, `std`, and `test`. Both structured metadata paths call this rule before
output registration or native helper execution. The generated namespace maps
also include the four implicit roots, so future contributors cannot bypass the
same ownership rule through a new entry source.

The warm compiler regression checks `std`, `core`, `alloc`, `test`, `crate`,
`self`, and `super` for both application and support dependencies. Every
request fails with `HXRS-CARGO-DEPENDENCY-KEY` and leaves the previous accepted
output byte-for-byte unchanged. `serde_json` remains a positive control in
both locations.

Focused verification passed:

- `npm run test:support-crate-boundary`: 21 of 21 tests.
- `npm run test:diagnostic-contract`.
- `node --test test/scripts/rust-cargo-metadata-grammar.test.js`.

This disposition reconciles the reviewed commit only. The correction still
requires a committed exact candidate, complete repository verification, the
unchanged independent-consumer check, and a fresh exact-commit Oracle review
before the publication task can close.
