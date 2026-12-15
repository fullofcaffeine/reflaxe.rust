#!/usr/bin/env python3
"""Check GC settings in fresh Haxe processes and exercise the launcher timeout."""

from __future__ import annotations

import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import time
import unittest

ROOT = Path(__file__).resolve().parents[2]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / "scripts" / "ci"))
from python_tool_commands import project_haxe_command, run_command


def compile_case(root: Path, work: Path, define: str | None, params: str | None, timeout_s: int = 300):
    report = work / "times.txt"
    args = [
        "-cp", str(root / "examples" / "hello"),
        "-lib", "reflaxe.rust",
        "-D", "reflaxe_rust_profile=portable",
        "-D", f"rust_output={work / 'out'}",
        "-D", "rust_no_build",
        "-D", f"reflaxe_rust_phase_times={report}",
        "-main", "Main",
    ]
    if define is not None:
        args.extend(["-D", define])

    # OCaml falls back to CAMLRUNPARAM when OCAMLRUNPARAM is missing.
    result = run_command(
        project_haxe_command(root, args), root, timeout_s,
        env={"OCAMLRUNPARAM": params} if params is not None else {},
        unset_env={"CAMLRUNPARAM"} if params is not None else {"CAMLRUNPARAM", "OCAMLRUNPARAM"},
    )
    text = report.read_text(encoding="utf-8") if report.exists() else ""
    match = re.search(r"garbage collector:.*minor heap (\d+) words, space overhead (\d+)", text)
    settings = (int(match[1]), int(match[2])) if match else None
    return result, settings


class CompilerGc(unittest.TestCase):
    def test_collector_settings(self):
        # Non-default starting values detect accidental resets as well as unwanted tuning.
        small = "s=512k,o=135"
        large = "s=8M,o=300"
        for define, params, expected in [
            (None, small, (512 * 1024, 135)),
            ("reflaxe_rust_gc=off", small, (512 * 1024, 135)),
            ("reflaxe_rust_gc", small, (4 * 1024 * 1024, 200)),
            ("reflaxe_rust_gc", large, (8 * 1024 * 1024, 300)),
            ("reflaxe_rust_gc=1048576,150", large, (1048576, 150)),
        ]:
            with self.subTest(define=define, params=params), tempfile.TemporaryDirectory() as directory:
                result, settings = compile_case(ROOT, Path(directory), define, params)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertEqual(settings, expected, "unexpected or missing collector settings in phase report")

    def test_invalid_setting(self):
        for value in ["fast", "4M,200", "4194304,99999999"]:
            with self.subTest(value=value), tempfile.TemporaryDirectory() as directory:
                result, _ = compile_case(ROOT, Path(directory), f"reflaxe_rust_gc={value}", None)
                self.assertNotEqual(result.returncode, 0)
                self.assertIn(
                    f"reflaxe_rust_gc expects `off` or `<minor heap words>,<space overhead>` (got `{value}`)",
                    result.stdout + result.stderr,
                )

    @unittest.skipUnless(os.name == "posix", "POSIX process-group ownership contract")
    def test_timeout_after_launcher_exits(self):
        # A disposable Lix shim exits immediately. Its child holds the output
        # pipes open and would write after the timeout if only the shim were killed.
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            shim = root / "node_modules" / "lix" / "bin" / "haxeshim.js"
            shim.parent.mkdir(parents=True)
            shim.write_text("""
const child = require('node:child_process').spawn(process.execPath, ['-e', `
  const fs = require('node:fs')
  fs.writeFileSync('ready', 'started')
  setTimeout(() => fs.writeFileSync('late', 'escaped'), 1700)
`], {stdio: 'inherit'})
child.unref()
process.exit(0)
""", encoding="utf-8")
            with self.assertRaises(subprocess.TimeoutExpired):
                compile_case(root, root, None, None, timeout_s=1)
            self.assertTrue((root / "ready").is_file(), "the disposable compiler did not start")
            time.sleep(2)
            self.assertFalse((root / "late").exists(), "the compiler kept writing after timeout")


if __name__ == "__main__":
    unittest.main()
