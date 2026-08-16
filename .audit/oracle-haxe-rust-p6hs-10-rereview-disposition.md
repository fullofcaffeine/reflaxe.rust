# Oracle re-review disposition: structured `rustCargo` grammar v1

## Local baseline

This disposition processes Oracle request `orq_20260812T013252Z_b464e18f` using
`gpt-5.6-sol` at `xhigh`. The request reviewed the exact revised patch after the first Oracle pass's
three major findings were implemented with failing-first regressions.

## Oracle claim matrix

| Oracle claim | Disposition | Local evidence and consequence |
| --- | --- | --- |
| Terminal-LF dependency names are now rejected before the ASCII-name regex. | Retained. | The exact regression failed before the fix and now passes at the authored name-value span. |
| The complete `rustCargo` compatibility entry is canonical and guard-enforced. | Retained. | Refresh replaces all old `rustCargo` entries with one cloned policy; exact deep equality and stale/duplicate mutations pass. |
| Non-object and missing-name errors now use the argument expression span. | Retained. | Exact ranges for `42` and `{version: "1"}` pass on repeated compilations; arity remains owned by the metadata span. |
| No new critical or major counterexample remains. | Retained. | Local inspection confirms structured names and values cannot emit the demonstrated invalid TOML, merge inputs are canonically ordered, and compatibility consumers cannot retain stale forms. |
| Single-declaration feature sorting, more positive escaping cases, and exact ranges for every old mutation are optional. | Deferred as optional. | None changes the stated stable contract or exposes a demonstrated invalid/nondeterministic result. |

## Integrated conclusion

The second Oracle pass is `APPROVED`. No blocking finding remains, no owner decision is required,
and the evidence is sufficient to close only Bead `haxe_rust-p6hs.10`. The raw string passthrough
remains experimental and is intentionally outside structured-v1 validity.

## Verification and unresolved gaps

The focused compiler, real Cargo parser, compatibility refresh/guard, architecture sync/guard,
diagnostic ID/runtime, and diff checks all pass after the final fixes. The earlier full harness is
still accurately qualified: broad compiler/runtime stages passed, then current registry resolution
disagreed with the immutable `systems` baseline, and the same mismatch reproduces at unchanged commit
`75f743a8`. This approval neither refreshes nor closes that unrelated dependency-policy issue.
