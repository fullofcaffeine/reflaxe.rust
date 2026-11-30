# Ninth Oracle review disposition: bind observer checks to code declarations

## Local baseline

- Reviewed request: `orq_20260816T143033Z_aab34ef6`
- Reviewed exact commit: `7dfdbb31b7f85809d6e8adfd96d521709ff6ad9a`
- Bundle SHA-256: `989d3898cb49a0ee602b6c4051fc85057f77a2a97fb8868465b0cc98add2796d`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that duplicate raw decoys and whole-function matching closed the prior comment bypass.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| Legal Haxe comment trivia can hide the compiled declaration from the raw uniqueness regex. | Retained | Declaration discovery now uses a same-length lexical view with comment and string contents masked. Comments remain whitespace, so `function /*gap*/ name` and `name /*gap*/ (` identify the operative code declaration. |
| Exact-signature extraction can still select a correct comment or string decoy. | Retained | The extractor now starts only at the single declaration found in masked code. Brace balancing also uses masked code, so braces in comments and strings cannot end the operative slice. |
| First-occurrence mutations can damage decoys and pass vacuously. | Retained | `replaceUnique` requires each mutation target to occur exactly once in the clean fixture and asserts the result differs before the validator is expected to throw. Trivia-decoy mutations broaden the operative classifier before adding the decoy. |
| Current fixture, runtime behavior, and earlier policy-to-report controls remain correct. | Retained | No fixture, checker, compiler, runtime, std, policy, or generated report changed. All earlier controls remain intact. |
| A full parser or broader machinery is unnecessary. | Retained | The focused scanner masks line comments, nested block comments, and single- or double-quoted strings while preserving offsets and newlines. |

## Integrated conclusion

The medium finding was reproduced and accepted. Raw uniqueness did not establish that inspected text was compiled code. The contract now locates one actual declaration in a trivia-masked view, balances only code braces, and applies the existing complete-function assertion to the corresponding raw slice. Mutations are explicitly non-vacuous.

## Verification and remaining gap

Contract-first red: a correct block-comment classifier followed by a broadened compiled declaration using `function /*gap*/ classifyIo` did not throw under the raw scanner.

Corrected focused verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`, including operative, plain-decoy, and comment-trivia/string-decoy mutations;
- direct `python3 scripts/ci/check-portable-sys-failures.py`, including generated Rust and subprocess observations.

The complete staged-tree `npm run hooks:check` gate passed, including compatibility, evidence,
release, watcher, developer-workflow, and cleanup stages. Another exact corrected-commit Oracle
review remains required before Bead closure.
