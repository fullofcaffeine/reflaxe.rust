# Eighth Oracle review disposition: reject raw-source observer decoys

## Local baseline

- Reviewed request: `orq_20260816T135250Z_2b3b68ad`
- Reviewed exact commit: `b6c3db76bc940146191d03c380e2fa877355952f`
- Bundle SHA-256: `222e0c43dd42d78c239cc68d2309120cd83c269c340afefc42248f6f02d58a94`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that function-scoped extraction, complete classifier matching, both catch checks, and three mutations closed the prior structural gap.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| A commented correct classifier can precede a broadened compiled classifier and satisfy first-occurrence extraction. | Retained | The contract now requires exactly one raw `function classifyIo(` occurrence and still anchors the complete extracted function. A commented decoy plus the compiled declaration is rejected. |
| Commented catch text can satisfy unanchored checks while operative catch branches return `io_custom` directly. | Retained | The complete `catchIo` and `stdinRead` function shapes are now anchored from signature through closing brace. Comments, extra statements, direct accepted markers, and changed Eof ordering fail. |
| Existing mutations can target decoys and pass without testing operative code. | Retained | Three additional mutations place correct text in comments while making the compiled classifier, shared catch, or stdin catch wrong. Each complete mutated source must fail the baseline validator. |
| Current fixture, runtime observer, and earlier evidence-path corrections remain correct. | Retained | No fixture, checker, runtime, std, policy, or generated-report behavior changed. Direct commands, getenv observation, attribution, reachability, POSIX, active-target, and flush controls remain intact. |
| A parser, hashes, duplicate inventory, or broader runtime machinery are unnecessary. | Retained | The correction adds only uniqueness and complete-function assertions to the existing focused source contract. |

## Integrated conclusion

The medium finding was reproduced and accepted. Raw comments could previously act as evidence for compiled behavior. The focused contract now rejects duplicate target declarations in raw source and requires the entire expected shape of each small fixture function, so decoys and operative regressions cannot coexist unnoticed.

## Verification and remaining gap

Contract-first red: a commented correct classifier followed by a compiled classifier that accepted `OutsideBounds` did not throw under the prior first-occurrence extractor.

Corrected focused verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`, including the three earlier operative mutations and three new comment-decoy mutations;
- direct `python3 scripts/ci/check-portable-sys-failures.py`, including generated Rust and subprocess observations.

The complete staged-tree `npm run hooks:check` gate passed, including compatibility, evidence,
release, watcher, developer-workflow, and cleanup stages. Another exact corrected-commit Oracle
review remains required before Bead closure.
