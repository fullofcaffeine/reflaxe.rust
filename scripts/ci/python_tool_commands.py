"""Build and run cross-platform commands for project-owned CI tools.

Why
---
Lix exposes Haxe through an extensionless Node shim. Git Bash can execute that shim directly on
Windows, but native Python ``subprocess`` cannot resolve it as a Windows executable.

What
----
``project_haxe_command`` returns a command that launches the repository-pinned Lix Haxe shim through
the active Node executable instead of relying on shell-specific shim behavior.
``run_command`` gives a test command its own POSIX process group so a compiler
cannot keep writing after a timeout when its launcher has already exited.

How
---
The caller supplies ordinary Haxe arguments. The helper validates both Node and the installed project
shim, then returns a list suitable for ``subprocess.run(..., shell=False)`` on Unix and Windows.
"""

from __future__ import annotations

import os
from pathlib import Path
import shutil
import signal
import subprocess


def project_haxe_command(root: Path, arguments: list[str]) -> list[str]:
    node = shutil.which("node")
    if node is None:
        raise AssertionError("project Haxe command requires Node on PATH")

    shim = root / "node_modules" / "lix" / "bin" / "haxeshim.js"
    if not shim.is_file():
        raise AssertionError(f"project Lix Haxe shim is missing: {shim}")

    return [node, str(shim), *arguments]


def run_command(
    cmd: list[str],
    cwd: Path,
    timeout_s: int,
    env: dict[str, str] | None = None,
    unset_env: set[str] | None = None,
) -> subprocess.CompletedProcess[str]:
    """Run a fresh compiler or tool and stop its owned POSIX group on failure to finish."""
    merged_env = os.environ.copy()
    merged_env["HAXE_NO_SERVER"] = "1"
    if env:
        merged_env.update(env)
    for name in unset_env or set():
        merged_env.pop(name, None)
    if os.name != "posix":
        # Windows has no killpg equivalent. Preserve its existing behavior until
        # a tested Job Object owner can contain launcher descendants (haxe_rust-fgr9).
        return subprocess.run(cmd, cwd=cwd, capture_output=True, text=True, timeout=timeout_s, env=merged_env)

    # Lix can launch Haxe as a child. Killing only Lix lets that compiler keep
    # writing after the case times out. A fresh session gives this invocation
    # its own process group; no other harness or editor process belongs to it.
    # Compiler launchers must keep children in this process group (no setpgid
    # or setsid escape); this is group ownership, not arbitrary tree containment.
    with subprocess.Popen(cmd, cwd=cwd, stdout=subprocess.PIPE, stderr=subprocess.PIPE,
                          text=True, env=merged_env, start_new_session=True) as process:
        try:
            stdout, stderr = process.communicate(timeout=timeout_s)
        except BaseException:
            # Clean up on timeout and interruption. SIGKILL also stops children
            # that ignore SIGTERM. Drain pipes and reap the direct child before
            # returning control to the case runner; retain the original error.
            try:
                os.killpg(process.pid, signal.SIGKILL)
            except ProcessLookupError:
                pass
            process.communicate()
            raise
        return subprocess.CompletedProcess(cmd, process.returncode, stdout, stderr)
