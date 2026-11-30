# Oracle review disposition: haxe_rust-p6hs.12

## Local baseline

The first review examined the new CI supply-chain policy, workflow pins, Gitleaks installer, tests, and documentation at repository commit `75f743a8`. The working tree also contained unrelated concurrent work, so the review bundle contained only this task's files.

## Finding disposition

1. **Semantic YAML bypass — accepted and fixed.** The guard now parses workflows with the `yaml` package. Tests cover flow mappings, quoted keys, duplicate keys, merge keys, alternate workflow extensions, and job-level reusable workflows.
2. **Mutable local actions — accepted and fixed.** The policy rejects every `./` workspace action. It also rejects Docker actions until the repository defines a digest policy.
3. **Uncontrolled job write permissions — accepted and fixed.** The policy records the only two jobs that can write. It checks their trigger, condition, and dependencies, and rejects any unlisted write permission.
4. **Installer ordering proof — accepted and fixed.** The installer test now sends changed archive bytes through the normal installation path and proves that extraction, execution, and installation do not occur before checksum acceptance. A reported-version mismatch also fails before installation.
5. **Comment-only Gitleaks wiring — accepted and fixed.** The guard checks parsed active run steps and rejects direct download or extraction commands that bypass the shared installer.
6. **Dispatch-prevention documentation claim — accepted and fixed.** The guide now distinguishes repository source gates from optional GitHub host policy. It also documents the manual repair workflow as the explicit write exception.

## Verification

The corrected implementation passes the focused policy, installer, security-wiring, release-policy, release-workflow, hook-wiring, hook-installation, CI-harness, documentation-navigation, local-path, and npm-audit-policy checks.

## Conclusion

All six findings were retained as valid and remediated. No finding was rejected or deferred. A fresh Oracle review must evaluate the exact corrected evidence before this release-security task can close.
