# Fourth Oracle review disposition: operation evidence reachability

## Local baseline

- Reviewed request: `orq_20260816T110028Z_f39e089c`
- Reviewed exact commit: `0e6b3ad5f66ae1bb92d879e3e79566293a5e618b`
- Bundle SHA-256: `a1f3ce983a389828320c49a307ac98110c12e6b3982dea8a666a70cb4f3e49e1`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that the four previously reported coordinated policy mutations were closed, but fixture-to-operation reachability had not received an independent source-level challenge.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| The portable Sys scope claims `Sys.setCwd` without invoking it. | Retained | The fixture had no `Sys.setCwd` call. A new mode now passes a guaranteed-missing path, catches the String failure, proves cwd is unchanged, and proves execution continues. |
| One catch region cannot independently prove stream write and flush operations. | Retained | The old stdout/stderr modes called `writeString` then `flush`; an early write failure skipped flush. New modes call direct public `writeBytes` or `Sys.print` only. The two flush claims and extra obligations were removed. A 2 KiB payload forces the buffered stdout call to cross the broken descriptor during the claimed operation. |
| A successful non-POSIX skip cannot be operation evidence. | Retained | The checker now fails before execution outside POSIX. The generated evidence notes and public systems documentation state that this command is POSIX-only; Windows retains separately scoped smoke evidence. |
| `EventLoop.loop` was credited without calling the public method. | Retained | The old fixture reached only the internal loop through `createWithEventLoop`. A new isolated mode schedules one callback, calls public `loop.loop()`, and proves the callback ran before the method returned. |
| `sys_getenv_null` inherited the key and did not assert a missing-variable precondition. | Retained | Strict evidence mode now removes the exact key from interpreter, compile, Cargo build, and Rust runtime environments, and rejects reference output other than exact `null\n`. A run with the parent key deliberately set to `present` still proved `null`. |
| Checked evidence scopes could move onto an excluded operation and become inert. | Retained | Scope targets now receive the same checked-type and active proof-bearing contract validation as extra obligations. A coordinated move to excluded `Sys.putEnv` fails. |
| Runner hashing or a second operation inventory is unnecessary. | Retained | The correction stays in the existing policy, fixture, and runner boundaries. No hash registry or duplicate public-operation list was added. |

## Integrated conclusion

All material findings were reproduced and accepted. The policy-level counterexamples from the request remain closed. The further correction makes the mapped executable scopes truthful at the public call boundary and narrows two unproved flush claims instead of inferring them from adjacent failures. The POSIX/Linux evidence lane is now explicit and fail-closed; this resolves the platform choice without broadening Windows claims.

## Verification and remaining gap

Contract-first red results:

- `node test/scripts/runtime-e2e-contract.test.js` failed because non-POSIX refusal and direct public-call modes were absent.
- `npm run test:semantic-confidence-operation-coverage` failed because an evidence scope moved to excluded `Sys.putEnv` without rejection.

Corrected focused verification passed:

- runtime E2E structure contract and operation-policy mutation suite;
- public compatibility refresh/test and deterministic semantic-confidence generation/check;
- POSIX portable Sys subprocess matrix with direct `setCwd`, `Sys.print`, stdout/stderr `writeBytes`, and stdin observers;
- thread/EventLoop lifecycle subprocess matrix with direct public `EventLoop.loop()`;
- strict `sys_getenv_null` while the parent environment deliberately set the missing key;
- strict `int64_parity` and `json_stringify_replacer` semantic evidence cases.
- complete staged-tree `npm run hooks:check`, including compatibility, deterministic evidence,
  release, watcher, developer-workflow, and cleanup gates.

An exact corrected-commit Oracle re-review remains required before the Bead can close.
