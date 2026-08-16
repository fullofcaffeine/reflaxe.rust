# Eleventh Oracle review disposition: reject inline conditionals

## Local baseline

- Reviewed request: `orq_20260816T154903Z_6ba9b033`
- Reviewed exact commit: `2b852e4e6337e5fe48aad16f0f0fbe27712d8577`
- Bundle SHA-256: `c844d419f1f684b77de09429c1193d6bdd1806fd1e22d8549ad1d6cb2a7bbe72`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that the explicit fixture subset rejected inactive conditionals and EReg decoys.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| Haxe conditional directives are not line-oriented, so inline directives bypass the line-anchored rejection. | Retained | The masked-code guard now rejects `#if`, `#elseif`, `#else`, and `#end` anywhere, independent of line layout. |
| The existing conditional mutation could fail from duplicate visible declarations without proving the directive guard. | Retained | A new inline mutation exposes exactly one contiguous scanner-visible decoy while hiding the broadened operative name behind inline conditionals. It fails only when conditional tokens are rejected. |
| Remaining scanner, mutation, fixture, checker, and runtime paths are sound. | Retained | No other code or behavior changed. The direct subprocess matrix continues to prove current Error.Custom and Eof outcomes. |

## Integrated conclusion

The medium finding was reproduced and accepted. Conditional rejection now applies to tokens anywhere in masked fixture code, and the focused mutation specifically proves this guard rather than relying on declaration uniqueness.

## Verification and remaining gap

Contract-first red: the inline conditional mutation with one scanner-visible decoy did not throw under the line-anchored directive check.

Corrected focused verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`;
- direct `python3 scripts/ci/check-portable-sys-failures.py`.

The complete staged-tree hook gate also passed with `npm run hooks:check`.

Another exact corrected-commit Oracle review remains required before Bead closure.
