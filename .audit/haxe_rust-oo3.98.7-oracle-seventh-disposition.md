# Seventh Oracle review disposition: mutation-tested stream observer contract

## Local baseline

- Reviewed request: `orq_20260816T132607Z_1dee8062`
- Reviewed exact commit: `eb1dd898865cf3a76842489f255e8e396e48377c`
- Bundle SHA-256: `cdd0afe675e57e0e878af7db5aa67b76b70b182ed75469302eef93cd887fc54a`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that the implementation and runtime observer were correct and that the existing structural assertion protected the constructor distinction.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The fixture implementation correctly accepts only `Error.Custom` and preserves stdin `Eof` separately. | Retained | No Haxe fixture, checker, runtime, std, policy, or generated-report implementation change is required. |
| The structural assertion can pass with an added `OutsideBounds -> io_custom` arm. | Retained | The contract now extracts the complete `classifyIo` function and requires exactly the `Custom(_) -> io_custom` and wildcard `wrong_io_error` arms. An in-memory extra-arm mutation must fail. |
| The structural assertion does not prove credited catch paths call the classifier. | Retained | Function-scoped checks require the shared `catchIo` Error branch to return `classifyIo(error)` and the stdin Error branch to assign it after the distinct Eof branch. In-memory direct-marker mutations for both paths must fail. |
| The policy-to-report path and all earlier corrections remain correct. | Retained | Direct commands, injective getenv observation, narrow attribution, absolute missing command, active-target checks, POSIX applicability, and flush narrowing are unchanged. |
| Broader fixture machinery, runner hashes, or a duplicate inventory are unnecessary. | Retained | The correction stays in the existing focused structural contract and uses three local source mutations. |

## Integrated conclusion

The medium finding was reproduced and accepted. The product behavior at the reviewed commit was correct, but its regression guard did not protect the full claim. The focused contract now binds the exact classifier body to both credited Error catch paths and proves that the concrete bypass mutations are rejected.

## Verification and remaining gap

Contract-first red: the added `OutsideBounds -> io_custom` mutation did not throw under the old broad file-level regular expression.

Corrected focused verification passed:

- `node test/scripts/runtime-e2e-contract.test.js`, including all three in-memory mutations;
- direct `python3 scripts/ci/check-portable-sys-failures.py`, including generated Rust and subprocess observations.

The complete staged-tree `npm run hooks:check` gate passed, including compatibility, evidence,
release, watcher, developer-workflow, and cleanup stages. Another exact corrected-commit Oracle
review remains required before Bead closure.
