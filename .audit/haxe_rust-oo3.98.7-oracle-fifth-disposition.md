# Fifth Oracle review disposition: direct command authority and injective null evidence

## Local baseline

- Reviewed request: `orq_20260816T115119Z_a3829095`
- Reviewed exact commit: `e169025f665facd65650e58d2317829356d80930`
- Bundle SHA-256: `a12dab3276c4dce121e45df181f3ecb437533bf6943c48dcb303f7d028154038`
- Local processor: GPT-5.6 Sol at `xhigh`
- Before reading the response, the checkout was clean at the reviewed commit. The provisional local conclusion was that the prior direct-call, POSIX, active-target, flush-scope, and missing-key controls were correct; command composition and value-observer injectivity had not yet been challenged independently.

## Oracle claim matrix

| Oracle claim | Disposition | Local check and consequence |
| --- | --- | --- |
| `npm run` executes unchecked matching `pre` and `post` scripts even when the main body is exact. | Retained | Fixed adapters now expose direct `node` or `python3` argument vectors. Exact npm aliases remain convenience contracts, but lifecycle sidecars cannot alter the reported or admission-sensitive execution. A sidecar mutation is covered while all three fixed report commands are asserted direct. |
| Printing `null` for both Haxe null and a target string `"null"` is non-injective. | Retained | The fixture now prints `missing` for null and `present:<value>` otherwise. Strict evidence requires exact reference output `missing\n`, so a non-null `"null"` target value becomes `present:null` and fails. |
| Receiver acquisition and byte length inside stream catch regions weaken future one-call attribution. | Retained | Stdout, stderr, stdin, byte buffers, and lengths are prepared before the caught expression. Each catch now contains only the credited public call. |
| A bare missing executable name leaves an ambient PATH precondition. | Retained | The checker supplies a guaranteed-missing absolute path beneath its fresh temporary directory; the fixture passes that exact path to `Sys.command`. |
| Prior reachability, POSIX applicability, active-target symmetry, and flush narrowing are closed. | Retained | Source and generated-report spot checks match the review. Both flush operations remain visible and missing with no failure proof credit. |
| Runner hashes or another inventory are unnecessary. | Retained | The correction changes only the existing adapter command vectors, fixtures, runner expectation, tests, and generated documentation. |

## Integrated conclusion

Both blockers and both low-risk hardenings were reproduced and accepted. The admission-sensitive report now identifies direct processes rather than a composable package-manager lifecycle. The getenv observer now uniquely identifies the null branch. Existing exact convenience aliases remain validated for developer use without serving as proof authority.

## Verification and remaining gap

Contract-first red results:

- operation coverage failed because fixed evidence still reported `npm run`;
- runtime E2E structure failed because the getenv reference still expected the ambiguous `null` marker.

Corrected focused verification passed:

- operation-policy mutations, including lifecycle sidecars, and runtime E2E structure;
- deterministic evidence generation/check and public compatibility test;
- all six direct commands printed by the generated report;
- adversarial `sys_getenv_null` with the parent key set to `present`;
- direct POSIX portable Sys and thread/EventLoop generated-Rust subprocess matrices.
- complete staged-tree `npm run hooks:check`, including compatibility, evidence, release, watcher,
  developer-workflow, and cleanup stages.

Another exact corrected-commit Oracle review remains required before Bead closure.
