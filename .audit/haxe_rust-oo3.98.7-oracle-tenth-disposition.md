# Tenth Oracle review disposition: reject inactive and EReg decoys

## Local baseline

- Reviewed request: `orq_20260816T150840Z_9a07860d`
- Reviewed exact commit: `e1c684401275dd27c046d448f9c6bd9f7628e224`
- Bundle SHA-256: `cc83478a17415886a9176ffab62109e57acc07168b00fff157ae2cdcb5068da2`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that code-aware masking and unique operative mutations closed comment and string decoys.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| An inactive conditional branch can hold the expected decoy while modifier ordering hides the compiled declaration. | Retained | Declaration discovery now finds `function <name>(` independently of modifiers. The fixed fixture contract also rejects conditional-compilation directives rather than trying to evaluate defines. |
| An Haxe EReg literal can contain expected declaration text. | Retained | The focused scanner rejects `~/` literals in code. The fixture does not need EReg syntax, so unsupported syntax fails closed without a parser. |
| UTF-16 code-point versus code-unit indexing breaks offset preservation. | Retained | The mask buffer now uses `split('')`, matching JavaScript string indexing and length. A positive emoji comment containing braces must preserve successful extraction. |
| Existing mutation replacements are non-vacuous. | Retained | `replaceUnique` continues to require one target and a changed result before every negative validation. |
| Current product behavior and earlier evidence controls remain correct. | Retained | No fixture, checker, compiler, runtime, std, policy, or generated report changed. |

## Integrated conclusion

The medium finding and the offset hardening were reproduced and accepted. The scanner now defines an explicit fixture subset: no conditional compilation and no EReg literals. Within that subset, it identifies declarations regardless of modifier ordering, masks comments and strings, balances only code braces, and preserves UTF-16 offsets.

## Verification and remaining gap

Contract-first red: an inactive correct classifier followed by a compiled `static public function` classifier accepting `OutsideBounds` passed the prior declaration matcher.

Corrected focused verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`, including inactive-branch, EReg, comment/string/trivia, operative, and Unicode-offset cases;
- direct `python3 scripts/ci/check-portable-sys-failures.py`, including generated Rust and subprocess observations.

The complete staged-tree `npm run hooks:check` gate passed, including compatibility, evidence,
release, watcher, developer-workflow, and cleanup stages. Another exact corrected-commit Oracle
review remains required before Bead closure.
