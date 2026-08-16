# Fourteenth Oracle review disposition: close external macro paths

## Local baseline

- Reviewed request: `orq_20260816T173042Z_90e813a1`
- Reviewed exact commit: `ae7d10dadb879697eafdfafe25a028bf1f9c11dd`
- Bundle SHA-256: `8185a2032ed7daa2bb2ed4476b5343f0c6209538186dbeca0a1de4597f99e9f1`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that all previously demonstrated decoy paths were closed inside the explicit scanner subset.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| Inline markup consumed by an external expression macro can expose trusted code-like text to the scanner while Haxe treats it as opaque data. | Retained | The exact markup-shaped classifier decoy falsely passed before correction. Code-state `<` followed by an ASCII letter now fails closed before brace analysis. |
| Inherited `@:autoBuild` can rewrite `Main` through an implemented interface without metadata appearing in `Main.hx`. | Retained | The scanner now requires the masked class header through its opener to be exactly the admitted no-heritage `class Main {` shape. An `implements TransformingMarker` mutation is rejected. |
| Direct source checks alone remain vulnerable to future compiler transformations. | Retained | A new compiled `observer-controls` mode exercises `Custom`, `Blocked`, `Overflow`, and `OutsideBounds`, plus no-throw, typed Error, and non-Error catch paths. The Python runner requires exact output from the generated Rust executable. |
| The direct-depth, macro/metadata, CR, sibling, directive, trivia, EReg, modifier, and UTF-16 corrections remain valid. | Retained | All existing mutations and direct subprocess cases continue to pass. |

## Integrated conclusion

Both medium findings were reproduced and accepted. The bounded scanner now rejects the two external-module macro entry shapes that could hide broader compiled behavior. The new compiled controls make every classifier branch and each catch category directly observable, reducing dependence on source syntax alone.

## Verification and remaining gap

Contract-first red states:

- the inline-markup classifier mutation did not throw before markup rejection;
- the direct subprocess checker failed with an unknown-mode panic before the fixture implemented `observer-controls`.

Corrected verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`;
- direct `python3 scripts/ci/check-portable-sys-failures.py` with exact observer-control output;
- `npm run test:semantic-confidence-operation-coverage`;
- `npm run docs:check:evidence`;
- `npm run test:public-compatibility`;
- JavaScript and Python syntax plus diff checks;
- complete `npm run hooks:check` after removing exact ignored Python bytecode.

Another exact corrected-commit GPT-5.6 Pro review remains required before Bead closure.
