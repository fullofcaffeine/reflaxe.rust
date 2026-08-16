# Oracle review disposition: haxe_rust-p6hs.12 ninth pass

## Finding disposition

1. **Archive pathname race — closed.** Retained-buffer extraction passed the synchronized replacement test.
2. **Exact Node handoff — accepted and fixed.** The verified guard passes `process.execPath` as `GITLEAKS_NODE_BIN`. The installer requires an absolute executable path and invokes it directly. Ordinary local mode may still resolve Node when the trusted value is absent.
3. **stdin source path — accepted and fixed.** The installer uses a repository-root fallback when `BASH_SOURCE[0]` is absent under `bash -s`.
4. **Protected-mode test — accepted and fixed.** The installer test sends the real installer source through Bash standard input under the clean protected environment, verifies the archive, installs on Linux x64, and executes the installed fixture.

## Conclusion

The exact Node authority regression and stdin-mode coverage gap were fixed. Another exact-evidence pass is required because the ninth review returned CHANGES REQUESTED.
