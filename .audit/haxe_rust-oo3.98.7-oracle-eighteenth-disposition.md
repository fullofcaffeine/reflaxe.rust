# Eighteenth Oracle review disposition: state the evidence trust boundary

## Local baseline

- Reviewed request: `orq_20260816T211006Z_d80e1170`
- Reviewed exact commit: `bdd770fe05930299cdb2c87d1c9934ce51aede2b`
- Bundle SHA-256: `220905215ddbf79bffbfeb1a341f945232a873907cd549cbc397a01367f58527`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that compiler-selected source observation closed accidental classpath substitution.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| A malicious initialization macro can define `Main` in memory and print a forged `Parsed` line. | Rejected as an approval blocker | The repository treats the pinned Haxe/Lix toolchain and `reflaxe.rust` compiler macros as trusted test-harness inputs. A malicious compiler can fabricate any generated crate or test result, so the evidence command does not claim protection from hostile harness code. |
| A malicious macro can overwrite and restore the isolated source around parsing. | Rejected as an approval blocker | This requires trusted compiler code to attack its own test input. The validated-buffer copy closes ordinary workspace races; protecting against hostile macros requires an external sandbox or upstream compiler authority outside this evidence contract. |
| The verbose origin observer is not cryptographic authentication against macro output. | Retained | The runner documentation now states that the observer detects accidental or fixture-controlled source substitution. It does not claim authentication against the compiler or its macros. A JavaScript contract protects this wording. |
| Node, Lix, and the Haxe executable are not attested inside this runner. | Rejected as a separate blocker | `.haxerc` pins Haxe 4.3.7, `package.json` and `package-lock.json` pin Lix 15.12.4, and repository CI owns installation. Toolchain bytes are an external trust root for this test, as they are for other compiler tests. |
| The seventeenth classpath-order and hash-to-copy corrections are closed. | Retained | The final isolated classpath, real compiler source observer, and validated-buffer write remain in place and pass direct generated-Rust execution. |

## Integrated conclusion

The technical capability described by Oracle is real, but its severity depends on an adversarial compiler-macro threat model that this repository does not use. Tests cannot establish semantic truth when the compiler and test harness deliberately collude to forge results. The owner decision is therefore explicit: pinned compiler tools and first-party compiler macros are trusted evidence-harness inputs. Fixture source, fixture-local imports, sibling sources, compiler resolution drift, generated Rust, and runtime behavior remain checked inputs and outputs.

## Verification and remaining gap

Contract-first red: `node test/scripts/runtime-e2e-contract.test.js` failed until the runner stated its compiler-toolchain trust boundary.

Corrected verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`;
- direct `python3 scripts/ci/check-portable-sys-failures.py` with compiler-origin checks and exact generated-Rust output;
- complete `npm run hooks:check` after removing exact ignored Python bytecode.

Another exact corrected-commit GPT-5.6 Pro review remains required before Bead closure. That review must assess false positives within the stated trusted-harness boundary rather than require self-authentication against malicious compiler code.
