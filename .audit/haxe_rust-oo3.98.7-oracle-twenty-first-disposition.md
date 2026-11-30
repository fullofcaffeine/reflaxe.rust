# Twenty-first Oracle review disposition: bind complete evidence modules

## Local baseline

- Reviewed request: `orq_20260817T000222Z_6246e3bc`
- Reviewed exact commit: `22c0d19ffd3cab9e4590c5dba2f8fce7148b8588`
- Bundle SHA-256: `e5fcc9af7b36a2c460d9fc7ea3137846b5cf45a739b95312c806957e20c3b7e4`
- Reviewed model: GPT-5.6 Pro at `xhigh`, with valid model proof
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that exact function-body hashes closed the twentieth findings.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The twentieth reachability and hard-coded-transcript mutations are closed. | Retained | Six Python functions and every credited Haxe method are exact-bound, and the focused mutation set passes. |
| Correctly hashed Python functions can be rebound before an unbound module entrypoint. | Accepted | Inserting `main = lambda: 0` reproduced the false positive while all selected function bodies remained unchanged. |
| An unhashed pre-call helper can print accepted stream transcripts and exit before credited operations. | Accepted | Replacing `closedPipePayload` with mode-specific output plus `Sys.exit(0)` preserved every credited method body and reproduced the acceptance gap. |
| The complete Python runner must have an independent fixed hash. | Accepted | The JavaScript contract now fixes the full runner SHA-256 and rejects the entrypoint-rebinding mutation. Function hashes remain for more useful drift diagnostics. |
| The complete Haxe fixture and runner declaration must share an independent fixed hash. | Accepted | The contract fixes the complete `Main.hx` SHA-256 and requires the runner's `EXPECTED_MAIN_SHA256` value to equal that independent anchor. The pre-call-helper mutation fails. |
| No other critical, high, or medium issue was found in the supplied boundary. | Retained pending corrected-commit review | The fix is narrow, but exact corrected-commit approval remains required before closure. |

## Integrated conclusion

Both findings are valid. Selected function hashes cannot prove module-level bindings or pre-call code outside those functions. Independent whole-module hashes are the clearest complete boundary. They close module-envelope changes without adding more parsing rules, while the selected function hashes keep failures understandable.

## Verification and remaining gate

Contract-first red: `node test/scripts/runtime-e2e-contract.test.js` accepted Python `main` rebinding before the complete-module anchors were added.

Corrected verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`, including entrypoint rebinding and pre-call transcript/exit mutations;
- direct `python3 scripts/ci/check-portable-sys-failures.py`, which generated, built, and ran the Rust observer;
- complete `npm run hooks:check` after exact ignored bytecode cleanup.

Another GPT-5.6 Pro review of the exact corrected commit remains required before Bead closure.
