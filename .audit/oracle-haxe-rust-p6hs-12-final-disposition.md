# Oracle final disposition: haxe_rust-p6hs.12

## Verdict

Oracle request `orq_20260812T050522Z_5924e70a` returned **APPROVED**. No concrete release blocker remains.

## Accepted evidence

- The exact candidate lockfile contains YAML 2.9.0 and matches `package.json`.
- A clean `npm ci --ignore-scripts --no-audit --no-fund` succeeded.
- The policy and installer tests passed with that clean dependency tree.
- Every workflow action uses its approved full commit SHA.
- Workflow and job permissions match the policy.
- Repair uses the default-branch-bound repository dispatch contract.
- The guard executes verified installer and scanner buffers without reopening mutable paths.
- The installer extracts the same retained archive bytes whose SHA-256 was accepted.
- The exact verified Node executable crosses every protected process boundary.

## Optional future work

Signed or hosted CI evidence can strengthen review provenance. It is not required for this task. Artifact attestations and dormant-approval cleanup also remain optional.

## Closure decision

All required implementation, documentation, tests, and independent review gates are complete. The Bead can close.
