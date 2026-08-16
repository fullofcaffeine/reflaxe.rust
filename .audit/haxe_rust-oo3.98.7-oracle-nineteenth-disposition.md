# Nineteenth Oracle review disposition: compare both process streams

## Local baseline

- Reviewed request: `orq_20260816T221648Z_b4df5cd7`
- Reviewed exact commit: `d81f4b61d0b9506023e2c24eba320a85063a5033`
- Bundle SHA-256: `cff1c22effeeb5ba43026cf8a212bd2b635026bb559e386e31269c4c729a03d1`
- Reviewed model: GPT-5.6 Pro at `xhigh`, with valid model proof
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that the explicit trusted-harness boundary closed the remaining ambiguity.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The eighteenth-review trust-boundary ambiguity is closed. | Retained | The runner and contract state that pinned Haxe, Lix, and first-party compiler macros are trusted. This review did not reopen hostile compiler behavior as an acceptance requirement. |
| `assert_process` compares only the selected stream and ignores unexpected output on the other stream. | Accepted | Every subprocess captures both streams, but the old selector decoded and compared only one. A runtime mutation could therefore print an unexpected diagnostic on the unused stream and still earn operation credit. |
| Every process case must state exact stdout and stderr expectations. | Accepted | The stream selector was replaced with two named expectations. Both captured streams are normalized and compared exactly. The unused stream is explicitly empty, including the unavailable side of each closed-pipe case. |
| Removing either stream comparison must fail the JavaScript contract. | Accepted | Two source mutations independently replace the stdout and stderr comparisons and must be rejected by the contract helper. |
| No other critical, high, or medium false-positive path remains in the supplied boundary. | Retained pending corrected-commit review | The correction is narrow, but this `thinking:xhigh` Bead still requires GPT-5.6 Pro approval of the exact corrected commit before closure. |

## Integrated conclusion

The finding is valid inside the declared trust boundary. The evidence command promises an exact process result, so success requires the expected exit status and exact contents of both captured streams. The corrected adapter no longer accepts unsolicited diagnostics on the non-observer stream.

## Verification and remaining gate

Contract-first red: `node test/scripts/runtime-e2e-contract.test.js` failed because the runner did not define and compare separate stdout and stderr expectations.

Corrected verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`, including independent stdout- and stderr-removal mutations;
- direct `python3 scripts/ci/check-portable-sys-failures.py`, which generated, built, and ran the Rust observer;
- complete `npm run hooks:check` after removing exact ignored Python bytecode artifacts.

Another GPT-5.6 Pro review of the exact corrected commit remains required before Bead closure.
