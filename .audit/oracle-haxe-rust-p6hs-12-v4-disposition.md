# Oracle review disposition: haxe_rust-p6hs.12 fourth pass

## Finding disposition

1. **Protected-step mutations — closed.** The five third-pass execution-control mutations failed as intended.
2. **Wrapper replacement — accepted and fixed.** The policy now stores a SHA-256 digest of the complete ordered security job, excluding only separately owned permissions. Adding a step before the protected command changes the digest and fails.
3. **Inherited shell environment — accepted and fixed.** The digest includes workflow-level environment and all job execution fields. Job- or workflow-level `BASH_ENV` changes fail, as do runner, container, timeout, defaults, and other job changes.
4. **Maintenance clarity — addressed.** A guard command prints the canonical digest after an intentional reviewed job change. The reusable guide explains that reviewers must inspect the job diff before accepting the new digest.

## Verification

Focused tests prove that wrapper replacement and both job- and workflow-level `BASH_ENV` mutations fail. The printed digest exactly matches policy. Policy, security-wiring, and release-workflow checks pass.

## Conclusion

The remaining blocker was remediated with one complete execution-envelope contract. Another exact-evidence review is required because the fourth pass returned CHANGES REQUESTED.
