# Oracle review disposition: haxe_rust-p6hs.12 fifth pass

## Finding disposition

1. **Direct job and environment mutations — closed.** The complete-job digest rejected the mutations covered by the fourth pass.
2. **Workflow run defaults — accepted and fixed.** Workflow-level defaults are now part of the digest. A custom default shell mutation fails.
3. **Mutable code between guard and scan — accepted and fixed.** Policy and installer mutation tests now run after the protected scan. The guard is immediately followed by the scan.
4. **Inherited Bash startup files — accepted and fixed.** Every pre-scan run step uses an absolute shell template that removes `BASH_ENV` and `ENV` before Bash starts.
5. **Protected scan bytes — accepted and fixed.** The policy records hashes for the wrapper, installer, and scanner. The guard verifies those bytes immediately before execution. A changed protected-file mutation fails.

## Verification

Focused policy tests reject workflow defaults, wrapper replacement, job/workflow `BASH_ENV`, and changed protected bytes. The release-workflow contract proves guard-then-scan ordering and the environment-scrubbing shell. Policy, wiring, release, and installer checks pass.

## Conclusion

Both unchanged-digest paths were closed with a small pre-scan execution closure. Another exact-evidence pass is required because the fifth pass returned CHANGES REQUESTED.
