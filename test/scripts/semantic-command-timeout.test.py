#!/usr/bin/env python3
"""Exercise the real semantic runner with bounded, disposable child processes."""
import contextlib
import importlib.util
import io
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
from unittest import mock

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("semantic_diff", ROOT / "test/run-semantic-diff.py")
runner = importlib.util.module_from_spec(spec)
sys.modules[spec.name] = runner
spec.loader.exec_module(runner)


class BuildFolders(unittest.TestCase):
    def run_two_cases(self, *options):
        """Runs `main` with a passing and a failing case, and returns the build folders that are left."""
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            cases = [runner.SemanticCase(name, root / name, root / name / "Main.hx") for name in ("fails", "passes")]

            def fake_run(case, _args):
                (runner.cargo_target_dir("core", case.case_id) / "debug").mkdir(parents=True)
                ok = case.case_id == "passes"
                return runner.CaseResult(case.case_id, ok, "done" if ok else "diff", "", 0.0)

            with mock.patch.object(runner, "CACHE_ROOT", root / "cache"), \
                    mock.patch.object(runner, "discover_cases", lambda _root: cases), \
                    mock.patch.object(runner, "run_case", fake_run), \
                    mock.patch.object(sys, "argv", ["run-semantic-diff.py", *options]), \
                    contextlib.redirect_stdout(io.StringIO()):
                self.assertNotEqual(runner.main(), 0)
                return sorted(path.name for path in runner.cargo_target_dir("core", "x").parent.iterdir())

    def test_only_a_failing_case_keeps_its_build(self):
        self.assertEqual(self.run_two_cases(), ["fails"])

    def test_keep_builds(self):
        self.assertEqual(self.run_two_cases("--keep-builds"), ["fails", "passes"])


class CommandLifecycle(unittest.TestCase):
    def test_success_failure_and_environment(self):
        with tempfile.TemporaryDirectory() as directory:
            code = "import os,sys; print(os.getcwd()); print(os.environ['HAXE_NO_SERVER']); print(os.getenv('REMOVED', 'absent')); print(os.environ['RETAINED']); print('diagnostic', file=sys.stderr); sys.exit(7)"
            result = runner.run_command([sys.executable, "-c", code], Path(directory), 10,
                                        env={"REMOVED": "value", "RETAINED": "explicit"}, unset_env={"REMOVED"})
            self.assertEqual(result.returncode, 7)
            self.assertEqual(result.stdout.splitlines(), [str(Path(directory).resolve()), "1", "absent", "explicit"])
            self.assertEqual(result.stderr, "diagnostic\n")
            ok = runner.run_command([sys.executable, "-c", "print('ok')"], Path(directory), 10)
            self.assertEqual((ok.returncode, ok.stdout), (0, "ok\n"))

    @unittest.skipUnless(os.name == "posix", "POSIX process-group ownership contract")
    def test_timeout_stops_descendant_without_touching_unrelated_process(self):
        self.assert_owned_timeout("time.sleep(5)")

    @unittest.skipUnless(os.name == "posix", "POSIX process-group ownership contract")
    def test_timeout_stops_descendant_after_launcher_exits(self):
        self.assert_owned_timeout("sys.exit(0)")

    @unittest.skipUnless(os.name == "posix", "POSIX process-group ownership contract")
    def test_interruption_stops_owned_descendant(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            child = (
                "import os,signal,sys,time; from pathlib import Path; "
                "time.sleep(0.2); os.kill(int(sys.argv[1]), signal.SIGINT); "
                "time.sleep(2); Path('escaped-interrupt').write_text('late output')"
            )
            launcher = (
                "import subprocess,sys,time; subprocess.Popen([sys.executable, '-c', "
                + repr(child) + ", sys.argv[1]]); time.sleep(5)"
            )
            # Only the disposable driver is interrupted. It imports the real
            # runner and owns its command group; no test/editor PID is signalled.
            driver = (
                "import os,runpy,sys; from pathlib import Path; "
                "sys.dont_write_bytecode=True; "
                "run=runpy.run_path(" + repr(str(ROOT / "test/run-semantic-diff.py")) + ")['run_command']\n"
                "try:\n"
                "    run([sys.executable, '-c', " + repr(launcher) + ", str(os.getpid())], Path.cwd(), 10)\n"
                "except KeyboardInterrupt:\n"
                "    sys.exit(88)\n"
            )
            result = subprocess.run([sys.executable, "-c", driver], cwd=root,
                                    capture_output=True, text=True, timeout=15)
            self.assertEqual(result.returncode, 88, result.stderr)
            time.sleep(2.2)
            self.assertFalse((root / "escaped-interrupt").exists(),
                             "interrupted commands must not leave children writing")

    def assert_owned_timeout(self, launcher_end):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            # Both children have bounded lifetimes even against the old broken runner.
            # The owned child ignores TERM to ensure cleanup is not best-effort only.
            child = "import signal,time; from pathlib import Path; signal.signal(signal.SIGTERM, signal.SIG_IGN); time.sleep(2); Path('escaped').write_text('late output')"
            launcher = "import subprocess,sys,time; subprocess.Popen([sys.executable, '-c', " + repr(child) + "]); print('started', flush=True); print('stderr-ready', file=sys.stderr, flush=True); " + launcher_end
            unrelated = subprocess.Popen([sys.executable, "-c", "import time; from pathlib import Path; time.sleep(2); Path('unrelated').write_text('alive')"], cwd=root)
            try:
                with self.assertRaises(subprocess.TimeoutExpired) as caught:
                    runner.run_command([sys.executable, "-c", launcher], root, 1)
                self.assertIn("started", str(caught.exception.output))
                self.assertIn("stderr-ready", str(caught.exception.stderr))
                unrelated.wait(timeout=10)
                time.sleep(0.2)
                self.assertTrue((root / "unrelated").is_file())
                self.assertFalse((root / "escaped").exists(), "timed-out descendants must not keep writing")
            finally:
                if unrelated.poll() is None:
                    unrelated.kill()
                unrelated.wait()


if __name__ == "__main__":
    unittest.main()
