# Oracle review disposition: haxe_rust-p6hs.12 sixth pass

## Finding disposition

1. **Workflow defaults and direct file changes — closed.** The fifth-pass corrections rejected these mutations.
2. **Pre-guard persistent state — accepted and fixed.** The npm audit program now runs after the scan. Before the closure, repository-controlled execution is limited to locked installation with lifecycle scripts disabled.
3. **npm and PATH control — accepted and fixed.** The workflow resolves and validates the exact `setup-node` executable, invokes the guard directly instead of through `npm run`, and uses `env -i` with a fixed system `PATH`.
4. **Check/use gap — accepted and fixed.** The guard now starts `/usr/bin/bash` itself immediately after validation. It passes a small allowlisted environment and launches the protected wrapper without a GitHub step boundary.
5. **Protected authority bytes — extended.** The guard script itself joins the wrapper, installer, and scanner in the protected hash map.

## Verification

The workflow contract proves exact Node resolution, tool-cache binding, clean environment, direct guard execution, combined guard-and-scan invocation, and that mutable audit/tests run afterward. All focused security and release checks pass.

## Conclusion

The time-of-check/time-of-use blocker was remediated. A fresh exact-evidence Oracle pass is required before closure because the sixth pass returned CHANGES REQUESTED.
