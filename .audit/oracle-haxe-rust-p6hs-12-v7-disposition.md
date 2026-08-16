# Oracle review disposition: haxe_rust-p6hs.12 seventh pass

## Finding disposition

1. **npm and PATH authority — closed.** The combined clean process passed the requested retests.
2. **Mutable pathname reopen — accepted and fixed.** The guard now retains the installer and scanner buffers that it hashes. It executes those exact buffers with `/usr/bin/bash -s` through standard input. Bash never reopens their workspace paths.
3. **Policy reread — accepted and fixed.** The guard passes the already parsed Gitleaks version, asset, and archive hash to the installer in an allowlisted environment. The installer does not reread policy in the protected CI path.
4. **Wrapper runtime path — removed.** The guard directly runs the verified installer and scanner buffers. The wrapper remains useful for ordinary local operation but is not part of the protected CI runtime chain.

## Verification

Focused tests assert that both installer and scanner execution consume the verified in-memory buffers and that the runtime does not reopen the wrapper path. Policy, installer, release-workflow, security-wiring, shell-syntax, and diff checks pass.

## Conclusion

The final pathname time-of-check/time-of-use race was closed by binding execution to verified bytes. A fresh exact-evidence pass is required because the seventh review returned CHANGES REQUESTED.
