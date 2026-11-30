# Fifteenth Oracle review disposition: bind the control transcript

## Local baseline

- Reviewed request: `orq_20260816T181739Z_0bb10af0`
- Reviewed exact commit: `1e8b65bdc8b6ac686b85d2aa1f0341b8b5ba918b`
- Bundle SHA-256: `9555b49be70c9e6dc1d5712b82a656a3b60d1bca48776aa729253117609ec7b4`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that source-transform entry paths and all classifier/catch branches were covered.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| Legal markup names can begin with `_`, `$`, `:`, or Unicode and bypass an ASCII-letter-only opener check. | Retained | The `<_Decoy>` mutation falsely passed before correction. Every code-state `<` now fails closed. ASCII, underscore, and empty-fragment markup mutations are covered. |
| Single-quoted Haxe interpolation re-enters code parsing while the masker previously hid the complete string. | Retained | `${` inside a single-quoted string now fails closed. A focused interpolation mutation protects the boundary without implementing a general interpolation parser. |
| The subprocess transcript was not source-bound to `observerControls`, `printOutcome`, or the dispatch branch. | Retained | The scanner now exact-matches all three direct method bodies. Mutations forge the dispatch, one observer outcome, and the output receiver; each is rejected. |
| The no-heritage guard and compiled classifier/catch controls are otherwise complete. | Retained | All four Error constructors, four catch categories, exact subprocess output, and the prior scanner mutations continue to pass. |

## Integrated conclusion

The medium finding was reproduced and accepted. The scanner now rejects every code-state markup opener, rejects the only Haxe string interpolation form relevant to this fixture, and binds the exact runtime transcript path from `main` through `observerControls` and `printOutcome`. A hard-coded transcript can no longer substitute for the credited calls.

## Verification and remaining gap

Contract-first red: the legal `<_Decoy>` markup mutation did not throw before broad markup rejection.

Corrected verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`;
- direct `python3 scripts/ci/check-portable-sys-failures.py` with exact observer-control output;
- `npm run test:semantic-confidence-operation-coverage`;
- `npm run docs:check:evidence`;
- `npm run test:public-compatibility`;
- JavaScript syntax and diff checks;
- complete `npm run hooks:check` after removing exact ignored Python bytecode.

Another exact corrected-commit GPT-5.6 Pro review remains required before Bead closure.
