# Twentieth Oracle review disposition: bind executable evidence bodies

## Local baseline

- Reviewed request: `orq_20260816T232633Z_8d2faec9`
- Reviewed exact commit: `fc61ab5a91668e1059ff48d0900ce5cdda1543c4`
- Bundle SHA-256: `5f792e7ef23baa912c6434e2915d7e64829f1c6ca0368ddaeea2e8803218df04`
- Reviewed model: GPT-5.6 Pro at `xhigh`, with valid model proof
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that exact dual-stream comparisons closed the nineteenth finding.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The current dual-stream implementation is correct. | Retained | The runner rejects nonzero status and compares both normalized streams against separate expected values. |
| Raw source predicates permit the comparisons and earlier Python guards to remain as unreachable text. | Accepted | An inserted early return reproduced the false positive. The contract now extracts complete top-level Python functions and checks exact body hashes for command execution, process observation, closed-pipe creation, fixture isolation, compiler origins, and the full mode runner. |
| Expected-value reassignment, return-code bypass, self-comparison, or fabricated results can preserve matching tokens. | Accepted | Independent mutations cover both expected streams, both self-comparisons, the return-code condition, early returns, and fabricated command, pipe, and mode results. |
| Six credited Haxe operations can be replaced with hard-coded transcripts. | Accepted | The old checks exact-matched only shared helpers, dispatch, and stdin. The contract now extracts and exact-binds all credited operation methods, including stdout/stderr writeBytes, Sys.print, setCwd, command, environment calls, and stdin read. |
| Each hard-coded credited transcript must fail before runtime execution. | Accepted | A mutation replaces each previously loose operation method with the expected transcript. Every mutation is rejected by the focused contract. |
| No critical or high issue was found. | Retained | The corrections are admission-test hardening; the current product runtime behavior remained correct and passed direct execution. |

## Integrated conclusion

Both findings are valid. A source contract must bind executable behavior, not tokens that may be unreachable or unrelated to the credited operation. Exact extracted-body hashes are the smallest complete guard for these fixed evidence fixtures and runner functions. They preserve readable source while making any behavioral drift an explicit reviewed contract update.

## Verification and remaining gate

Contract-first red: `node test/scripts/runtime-e2e-contract.test.js` accepted an early successful return before exact Python function binding.

Corrected verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`, including Python reachability/fabrication and all hard-coded credited-call mutations;
- direct `python3 scripts/ci/check-portable-sys-failures.py`, which generated, built, and ran the Rust observer;
- complete `npm run hooks:check` after exact ignored bytecode cleanup.

Another GPT-5.6 Pro review of the exact corrected commit remains required before Bead closure.
