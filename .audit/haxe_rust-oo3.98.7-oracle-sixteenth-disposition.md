# Sixteenth Oracle review disposition: close the fixture source boundary

## Local baseline

- Reviewed request: `orq_20260816T190507Z_47516b80`
- Reviewed exact commit: `6ade4947b4e09b6fbd67f6d301a01b350d387039`
- Bundle SHA-256: `3d27a7048a71c98f089fcf27b546465c50c606ee5a8d67633918b470b77c1370`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that the complete direct method bodies and generated subprocess transcript were bound.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| An explicit `import ForgedSys as Sys` can leave every matched method unchanged while rebinding all `Sys` calls. | Retained | The scanner validated only the `Main` class span. It now requires the exact module imports and no declarations or text after the class. The alias mutation fails. |
| A directory-level `import.hx` can inject the same alias without changing `Main.hx`. | Retained | The runner now accepts only `Main.hx` and `compile.hxml` in the fixture directory. It copies only the validated `Main.hx` into an isolated classpath. A mutation that admits `import.hx` fails. |
| An additional facade source can print the complete expected transcript before the real dispatch runs. | Retained | The exact fixture inventory and isolated classpath exclude sibling Haxe sources. A mutation that admits `ForgedSys.hx` fails. |
| The fifteenth-review markup, interpolation, and direct-body findings are closed. | Retained | All earlier scanner and transcript mutations continue to pass. The new source-closure checks add to those protections. |

## Integrated conclusion

The medium finding was reproduced and accepted. The complete Haxe module is now bound at two levels. The JavaScript contract fixes the allowed imports and module envelope. The Python runner checks the exact `Main.hx` SHA-256, rejects unexpected fixture files, and compiles a one-file isolated classpath. An import alias, directory-level default import, or sibling facade can no longer replace the credited runtime calls.

## Verification and remaining gap

Contract-first red: `node test/scripts/runtime-e2e-contract.test.js` failed because the runner had no complete-module hash or hermetic classpath guarantee.

Corrected verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`;
- direct `python3 scripts/ci/check-portable-sys-failures.py` with exact generated-Rust output;
- `npm run test:semantic-confidence-operation-coverage`;
- `npm run docs:check:evidence`;
- `npm run test:public-compatibility`;
- `git diff --check`;
- complete `npm run hooks:check` after removing exact ignored Python bytecode.

Another exact corrected-commit GPT-5.6 Pro review remains required before Bead closure.
