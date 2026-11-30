# Test runner process ownership

- A timeout must stop the command's owned descendants, not just its launcher.
  On POSIX, give each command a new session before signalling its process group.
  Children must retain that group; neither a new process group nor a new session
  is contained by this mechanism. Never signal a shared harness/editor group or
  discover kill targets by name.
- Keep `test/scripts/semantic-command-timeout.test.py` as the regression for
  semantic-diff timeout cleanup, including a launcher that exits before its child.
  Windows descendant containment remains tracked in `haxe_rust-fgr9`; do not
  claim that the POSIX regression proves Windows process-tree cleanup.
