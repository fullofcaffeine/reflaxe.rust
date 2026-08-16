# Oracle review disposition: haxe_rust-p6hs.12 second pass

## Local baseline

Oracle request `orq_20260811T230724Z_0f8ef7f2` reviewed the corrected selective bundle at base commit `75f743a8`. The bundle was 80,047 bytes with SHA-256 `0dc8e074ed4112c1185c44ed41f675a799a48aece416c25266879f4b140e1e5f`. The request explicitly disclosed that the packager excluded `package-lock.json`.

## Finding disposition

1. **Repair write authority — accepted and fixed.** Repair now uses only a typed `repository_dispatch` event. GitHub loads this workflow from the default branch. The policy requires that exact event and rejects any added trigger. The guide includes the new operator command and authority boundary.
2. **Gitleaks wiring failed open — accepted and fixed.** One exact wrapper installs the verified binary and immediately scans. The semantic guard requires the policy object, real workflow and job, exact whole-step command, and no `continue-on-error`. Mutations cover missing or retargeted policy, commented or missing scan, and error suppression.
3. **Duplicate JSON policy keys — accepted and fixed.** The guard performs duplicate-key detection before strict JSON parsing. Mutations cover the root schema key plus action, download, permission, and write-job sections.
4. **Documentation details — accepted and fixed.** The guide describes parsed values, distinguishes action host policy from reusable-workflow checking, and explains the default-branch repair event.
5. **Dormant approvals — deferred.** Rejecting unused approvals is useful future hardening, but the reviewer explicitly classified it as non-blocking. The current policy has no dormant approvals.

## Verification

All focused policy, installer, security-wiring, release, hook, CI-harness, documentation, path-privacy, shell-syntax, and npm-audit-policy checks pass after these changes.

## Conclusion

All three release-blocking findings were remediated. A third exact-evidence review is required because the second pass returned CHANGES REQUESTED.
