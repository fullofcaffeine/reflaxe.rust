# Thirteenth Oracle review disposition: close nested and CR decoys

## Local baseline

- Reviewed request: `orq_20260816T165546Z_9e6c462f`
- Reviewed exact commit: `120e624b94f5cd5e7e92d7781bf4ac732e36cb1b`
- Bundle SHA-256: `5c9dd88776a03e990b49fe62278ccbee16590465e1528cfe336986083db614ee`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that sibling-class ownership was closed because credited functions were discovered only inside the balanced `Main` span.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The sibling-class correction closes the exact prior ownership bypass. | Retained | No change was needed to the outer `Main` span ownership. The earlier mutation remains rejected because its sole method lies beyond `Main`. |
| A nested macro-reified class can still supply the sole trusted method inside the scanned `Main` span. | Retained | The exact macro-reification shape was added and falsely passed before correction. Target methods are now required at direct class-body depth, and masked `macro` syntax fails closed. |
| Compiler-transforming metadata can rewrite trusted source methods after the scanner sees them. | Retained | Masked `@:` syntax now fails closed. A focused `@:build` mutation protects that boundary. |
| A bare CR ends a legal Haxe line comment, but the masker previously waited for LF and could absorb the real `Main` boundary. | Retained | Line-comment masking now ends on CR or LF while preserving both code units. Raw function-line extraction also recognizes either boundary. The exact mixed-line-ending sibling bypass is covered. |
| Direct-member depth should be proved separately from macro rejection. | Retained and strengthened | A legal nested local-function decoy without macro or metadata syntax proves that only depth-one `Main` members can satisfy the observer. |
| Inline directives, ordinary trivia masking, EReg rejection, modifier discovery, and UTF-16 offsets remain sound. | Retained | All existing mutations continue to pass unchanged. |

## Integrated conclusion

Both medium findings were reproduced and accepted. The fixture-specific scanner now agrees with Haxe line-comment boundaries, trusts only direct `Main` methods, and fails closed on the macro and metadata features that could transform or reify misleading source. The separate nested-local mutation prevents the macro guard from masking a depth-filter regression.

## Verification and remaining gap

Contract-first red: the nested macro-reified classifier mutation did not throw before the correction.

Corrected verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`;
- direct `python3 scripts/ci/check-portable-sys-failures.py`;
- `npm run test:semantic-confidence-operation-coverage`;
- `npm run docs:check:evidence`;
- `npm run test:public-compatibility`;
- JavaScript syntax and diff checks;
- complete `npm run hooks:check` after removing the exact ignored Python bytecode created by the direct runner.

Another exact corrected-commit GPT-5.6 Pro review remains required before Bead closure.
