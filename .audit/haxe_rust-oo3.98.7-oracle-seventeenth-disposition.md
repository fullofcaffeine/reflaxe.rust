# Seventeenth Oracle review disposition: verify compiler-selected sources

## Local baseline

- Reviewed request: `orq_20260816T201237Z_16acb29e`
- Reviewed exact commit: `e6a66fd06961f9e710494ee8d9d6fe5c7236c459`
- Bundle SHA-256: `14df7748752100df4c505d75a6d525f9c025475ab5934094c098711fe22f1825`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that the fixture hash and isolated directory closed the Haxe source boundary.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| A classpath expanded by the later `-lib reflaxe.rust` can outrank the earlier isolated fixture path and supply another root `Main`. | Retained | The pinned Haxe verbose output confirmed this precedence. The runner now expands the library first and adds the isolated classpath immediately before `-main Main`. |
| Argument ordering cannot prove the selected module because initialization macros can add classpaths. | Retained | The runner now captures the real verbose compiler transcript. It requires exactly one parsed `Main.hx`, equal after real-path normalization to the isolated copy. |
| The selected `Sys.hx` must be the Rust target standard-library override. | Retained | The same compiler transcript must include the exact `std/rust/_std/Sys.hx` path. Missing or replaced target selection fails before Cargo or runtime credit. |
| Reopening `Main.hx` during copy creates a low-risk hash-to-copy race. | Retained | The runner now writes the already-validated byte buffer directly to the isolated path. |
| The sixteenth-review fixture-local alias, import, and facade paths are closed. | Retained | Exact imports, module envelope, fixture hash, inventory, isolated classpath, and all prior mutations remain enforced. |

## Integrated conclusion

The medium and low findings were reproduced or confirmed and accepted. The compile command now gives the isolated source the final ordinary classpath priority. More importantly, the evidence command checks which files the real pinned Haxe compiler parsed. A library classpath or initialization macro cannot substitute another `Main` or `Sys` without failing before runtime evidence is accepted.

## Verification and remaining gap

Contract-first red: `node test/scripts/runtime-e2e-contract.test.js` failed because the runner did not enforce library-before-fixture order, parsed-source observation, or buffered copying.

Corrected verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`;
- direct `python3 scripts/ci/check-portable-sys-failures.py` with exact generated-Rust output and compiler-origin checks;
- `npm run test:semantic-confidence-operation-coverage`;
- `npm run docs:check:evidence`;
- `npm run test:public-compatibility`;
- complete `npm run hooks:check` after removing exact ignored Python bytecode.

Another exact corrected-commit GPT-5.6 Pro review remains required before Bead closure.
