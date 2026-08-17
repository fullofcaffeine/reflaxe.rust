# Twenty-second Oracle review disposition: bind launcher and runtime origins

## Local baseline

- Reviewed request: `orq_20260817T033720Z_a8cec545`
- Reviewed exact commit: `1b0e1a8abc2ccc7db090070eadd514a786875474`
- Bundle SHA-256: `753ec52b28bf93103396450938c391292484f77d6028d2a525c31e910a789efb`
- Reviewed model: GPT-5.6 Pro at `xhigh`, with valid model proof
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that complete runner and fixture anchors closed the twenty-first findings.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The twenty-first Python rebinding and Haxe pre-call-helper findings are closed. | Retained | Independent complete runner and fixture hashes reject both focused mutations while earlier checks remain. |
| The imported launcher helper remains outside the complete runner envelope. | Accepted | Repository-owned helper rebinding could prevent pinned Haxe from running while preserving the runner and fixture hashes. The small launcher builder is now local to the whole-file-hashed runner. |
| The reviewed runtime source was not bound to the generated/build dependency. | Accepted | A path-specific direct failure could satisfy the fixture without executing the intended native branch. The contract and runner now share an independent `sys.rs` hash. |
| The runner must hash both reviewed and generated runtime bytes before build. | Accepted | A new origin check verifies the local source and generated `hxrt/src/sys.rs` against the same fixed hash immediately before Cargo metadata and build. |
| Cargo must resolve the root crate's `hxrt` dependency to the reviewed generated copy. | Accepted | The runner parses Cargo metadata, requires exactly the generated `hxrt/Cargo.toml`, and requires the root resolve node to depend on that exact package ID. |
| No other critical, high, or medium issue was found in the supplied boundary. | Retained pending corrected-commit review | Exact corrected-commit approval remains required before closure. |

## Integrated conclusion

Both findings are valid. The executable evidence envelope includes repository-owned launch code and the runtime source actually selected by Cargo. Inlining the small launcher avoids another hash relationship. Independent local/generated runtime hashes plus Cargo resolution metadata prove the built crate uses the reviewed runtime copy.

## Verification and remaining gate

Focused verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`, including external-launcher reintroduction and direct forged-`setCwd` mutations;
- direct `python3 scripts/ci/check-portable-sys-failures.py`, including real Cargo metadata origin checks, generation, build, and runtime matrix;
- complete `npm run hooks:check` after exact ignored bytecode cleanup.

Another GPT-5.6 Pro review of the exact corrected commit remains required before Bead closure.
