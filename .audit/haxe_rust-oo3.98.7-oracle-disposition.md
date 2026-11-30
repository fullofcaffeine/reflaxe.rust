# Oracle disposition for `haxe.rust-oo3.98.7`

Reviewed request: `orq_20260816T082744Z_6bfa470d`
Reviewed commit: `86dca65b8581f5e22a8738c8fb11840b28f0d8ab`
Oracle result: `CHANGES REQUESTED`

## Local conclusion before reconciliation

The first operation-level report is deterministic and complete only relative to mutable manifest fields. It is not yet safe as a stable-admission gate. Qualification must describe applicability and exclusions, not substitute for executable proof.

## Disposition

1. **Retained — critical: evidence scope is self-attested.** A local mutation attached the `sys_getenv_null` semantic fixture to `Date#getTime`; the generator accepted it as covered. The fix must give evidence a checked adapter and an exact reciprocal operation-claim list.
2. **Retained — major: operation contract reassignment can omit or weaken coverage.** Local mutations moved `Date#getTime` to `public-experimental` and reduced the operation count from 601 to 600, or moved it to `portable-call-stack-shape` and accepted structural proof. The fix must derive coverage from the containing portable type and permit only contract-owned exact member exceptions with reasons.
3. **Retained — major: qualification bypasses executable proof.** A local mutation admitted `portable-io-core`; `haxe.io.Input#read` remained accepted as `qualified` with no satisfying executable evidence. The fix must keep qualification orthogonal to proof and include qualified-but-unproved operations in the promotion-blocking queue.
4. **Retained — major: scalar overrides replace independent obligations.** The current model selects one proof class. The fix must use required proof-class sets, make additions cumulative, and reject any unreviewed replacement or weakening.

## Owner decision

For this task, `qualified` means that platform, environment, or claim boundaries are explicit. It is not proof. Every admitted operation must separately satisfy the executable proof set for the behavior its contract protects. A shape-only admission must say so through `compile_shape` and exclude observable runtime behavior.

## Required verification

- Wrong-operation semantic evidence fails.
- A portable operation cannot disappear through experimental/internal reassignment.
- A weaker portable contract cannot replace the containing contract without an exact reviewed exception.
- Qualified-but-unproved admission fails.
- Removing one item from a multi-class requirement fails.
- Refresh preserves the checked claim and exception policies byte-for-byte.
- Deterministic report generation and all focused public-compatibility checks pass.
