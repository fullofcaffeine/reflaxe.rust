# Oracle disposition: structured `rustCargo` grammar v1

## Local baseline

The reviewed working tree is based on commit `75f743a8` and implements Bead
`haxe_rust-p6hs.10`. Before reading Oracle's response, the local conclusion was that the two
fresh-context review blockers had been fixed and the narrow focused evidence was green. The full
harness was correctly qualified because its late fresh dependency baseline mismatch reproduces at
the unchanged reviewed commit.

This disposition processes Oracle request `orq_20260812T002809Z_365674cc`. The local processor is
`gpt-5.6-sol` at `xhigh`.

## Oracle claim matrix

| Oracle claim | Disposition | Local evidence and consequence |
| --- | --- | --- |
| A dependency name ending in LF passes the `$`-anchored regex and emits invalid TOML. | Retained and fixed. | A failing-first `name: "serde\\n"` mutation compiled before the fix. `CargoMetaRegistry` now rejects control characters in `name` before applying its ASCII-name regex. The exact value span is asserted. |
| Compatibility refresh preserves duplicate/stale `rustCargo` forms and the generated grammar omits enforced rules. | Retained and fixed. | Failing-first exact-policy assertions exposed the incomplete grammar. One canonical policy object now replaces the complete `rustCargo` entry, collapses duplicates, removes stale evidence/forms, restores missing policy data, and is checked exactly in guard mode. The grammar now records literal types, nonempty values, duplicate rejection, and split-merge rules. |
| Non-object arguments and missing-name objects use `MetadataEntry.pos` instead of the argument expression span. | Retained and fixed. | `scanMeta` now passes `entry.params[0].pos` to `addFromExpr`. Exact repeated-compilation assertions cover `42` at characters 13-15 and the missing-name object at characters 13-27. Arity errors still use the complete metadata-entry span. |
| Sorting first-declaration feature arrays is optional hardening. | Deferred as optional. | Authored order in one declaration is deterministic for the same source. Cross-declaration merges already deduplicate and sort, so this does not block the stated contract. |
| More positive escaping/Unicode cases and exact spans for every mutation would add defense in depth. | Deferred as optional. | The real Cargo parser covers accepted generated output, and the new exact regressions cover the source-attribution defects. These additions are useful but are not required for this narrow bead. |

## Integrated conclusion

All three blocking findings were concrete and are resolved at their narrow owners. Structured
metadata now rejects the demonstrated invalid TOML key, invalid-shape diagnostics point to the
authored argument, and compatibility generation has one exact source of truth rather than merging
old policy data. No owner decision is required.

Because Oracle returned `CHANGES REQUESTED` for a stable public contract, a new Oracle review must
inspect the exact revised patch before this bead closes.

## Verification and unresolved gaps

Actually run after the fixes:

- `npm run test:rust-cargo-metadata-grammar` — pass.
- `npm run test:generated-artifact-contract` — pass, including `cargo metadata` and Cargo failure propagation.
- `npm run docs:compatibility:refresh` — pass.
- `npm run test:public-compatibility` — pass.
- `npm run guard:public-compatibility` — pass.
- `npm run docs:sync:architecture-capability` — pass.
- `npm run guard:architecture-capability` — pass.
- `npm run test:architecture-capability` — pass.
- `npm run guard:diagnostic-contract` — pass.
- `npm run test:diagnostic-contract` — pass.
- `npm run test:diagnostic-contract:runtime` — pass.
- `git diff --check` — pass.

The earlier full harness is not claimed green: it passed all broad compiler/runtime phases and then
failed the immutable `systems` fresh-lock comparison, which reproduces unchanged at commit
`75f743a8`. That unrelated dependency-policy drift remains outside this bead.
