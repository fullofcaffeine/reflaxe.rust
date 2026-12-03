#!/usr/bin/env python3

"""Exercise portable Sys/std-stream failures at real process boundaries.

Why
---
Rust `unwrap()` panics and discarded `std::io::Error` values can look correct on happy paths while
making normal Haxe failures uncatchable. A subprocess is required to distinguish a Haxe exception
from process termination and to provide genuinely invalid stdin/stdout descriptors.

What
----
The contract builds one generated portable crate and proves that a closed stdout pipe throws typed
`haxe.io.Error`, an invalid stdin descriptor is not mistaken for EOF, real EOF remains `Eof`, and
the deliberately non-admitted `Sys.cpuTime` surface fails explicitly instead of returning wall time.

How
---
On POSIX, the child receives a pipe end that cannot perform the requested operation. The program
catches the failure and writes its continuation marker through the unaffected standard stream.
The CPU-time disposition check is platform-independent. Before Cargo runs, the harness installs the
reviewed portable lockfile and hashes every path and byte in the generated crate. It checks the same
digest again after the locked build and before any subprocess result receives evidence credit. Cargo
runs with a fresh home and a small explicit environment, and its complete resolved package set must
match the reviewed lock with registry sources located under that fresh home.

Trust boundary
--------------
The pinned Haxe, Lix, and reflaxe.rust compiler macros are trusted evidence-harness inputs. The
source checks reject accidental or fixture-controlled substitution. They do not claim protection
from compiler or macro code that deliberately forges its own diagnostics and generated program.
"""

from __future__ import annotations

from collections.abc import Mapping
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib


ROOT = Path(__file__).resolve().parents[2]
FIXTURE = ROOT / "test" / "runtime_e2e" / "portable_sys_failures"
EXPECTED_MAIN_SHA256 = "b42e9b66aedde4b4943ed9cd5519b28942e39ef9d2c9dd58b78927440512987e"
EXPECTED_SYS_RS_SHA256 = "f010fdb8b42a71ecea8be965a809356a9dc16aac6d65cf4d108333b918d09712"
EXPECTED_SYS_HX_SHA256 = "5e473605bc315be6d9af3273e327486c6bc61a4901fee8798d3fe12be106cd90"
EXPECTED_GENERATED_ENVELOPE_SHA256 = "8a45d7aaa4152deb08cd5a138a9a9c7690b0ab78771dbf8e8383132886362856"
CARGO_ENVIRONMENT_PASSTHROUGH = (
    "PATH",
    "HOME",
    "USERPROFILE",
    "SYSTEMROOT",
    "WINDIR",
    "TMPDIR",
    "TMP",
    "TEMP",
    "HTTP_PROXY",
    "HTTPS_PROXY",
    "ALL_PROXY",
    "NO_PROXY",
    "http_proxy",
    "https_proxy",
    "all_proxy",
    "no_proxy",
    "SSL_CERT_FILE",
    "SSL_CERT_DIR",
    "RUSTUP_HOME",
    "RUSTUP_TOOLCHAIN",
)


def project_haxe_command(root: Path, arguments: list[str]) -> list[str]:
    node = shutil.which("node")
    if node is None:
        raise AssertionError("project Haxe command requires Node on PATH")

    shim = root / "node_modules" / "lix" / "bin" / "haxeshim.js"
    if not shim.is_file():
        raise AssertionError(f"project Lix Haxe shim is missing: {shim}")

    return [node, str(shim), *arguments]


def canonical_temporary_root(temporary: str) -> Path:
    """Return the physical temporary root used by every generated and Cargo path.

    Why
    ---
    A caller can point `TMPDIR` through a symlink. Cargo searches configuration through the physical
    working-directory ancestry, so a lexical path scan can miss a wrapper configuration beside the
    symlink target.

    What
    ----
    The runner resolves the directory created by `TemporaryDirectory` before it derives any source,
    Cargo-home, target, manifest, digest, executable, or working-directory path.

    How
    ---
    Strict resolution requires the owned temporary directory to exist and removes every symlink
    component. The Cargo-config guard resolves its inputs again to keep the invariant local.
    """
    return Path(temporary).resolve(strict=True)


def run_checked(
    command: list[str], *, cwd: Path, env: dict[str, str] | None = None
) -> subprocess.CompletedProcess[str]:
    completed = subprocess.run(command, cwd=cwd, env=env, text=True, capture_output=True)
    if completed.returncode != 0:
        output = "\n".join(part for part in (completed.stdout, completed.stderr) if part)
        raise AssertionError(f"command failed ({completed.returncode}): {' '.join(command)}\n{output}")
    return completed


def assert_process(
    label: str,
    completed: subprocess.CompletedProcess[bytes],
    expected_stdout: str,
    expected_stderr: str,
) -> None:
    if completed.returncode != 0:
        raise AssertionError(
            f"{label} terminated instead of returning through Haxe catch (exit {completed.returncode})\n"
            f"stdout={completed.stdout!r}\nstderr={completed.stderr!r}"
        )
    actual_stdout = completed.stdout.decode("utf-8").replace("\r\n", "\n")
    actual_stderr = completed.stderr.decode("utf-8").replace("\r\n", "\n")
    if actual_stdout != expected_stdout:
        raise AssertionError(
            f"{label} stdout mismatch\nexpected={expected_stdout!r}\nactual={actual_stdout!r}"
        )
    if actual_stderr != expected_stderr:
        raise AssertionError(
            f"{label} stderr mismatch\nexpected={expected_stderr!r}\nactual={actual_stderr!r}"
        )


def run_with_closed_pipe(executable: Path, mode: str, broken_stream: str) -> subprocess.CompletedProcess[bytes]:
    read_fd, write_fd = os.pipe()
    os.close(read_fd)
    options: dict[str, object] = {
        "stdin": subprocess.DEVNULL,
        "stdout": subprocess.PIPE,
        "stderr": subprocess.PIPE,
    }
    options[broken_stream] = write_fd
    try:
        process = subprocess.Popen([str(executable), mode], **options)
        stdout, stderr = process.communicate(timeout=30)
        return subprocess.CompletedProcess(
            process.args,
            process.returncode,
            stdout if stdout is not None else b"",
            stderr if stderr is not None else b"",
        )
    finally:
        os.close(write_fd)


def prepare_fixture_source(temp_root: Path) -> Path:
    """Copy the one validated Haxe module into an isolated compiler classpath.

    Why
    ---
    An extra Haxe source or directory-level import can rebind names in `Main.hx` while its checked
    method text stays unchanged. Such a rebind can print a forged transcript before any probe runs.

    What
    ----
    The runner accepts the reviewed fixture inventory and exact `Main.hx` bytes only.

    How
    ---
    The SHA-256 check binds the complete module. The isolated directory excludes default imports,
    facade classes, and other sibling sources from the credited compilation.
    """
    fixture_entries = {path.name for path in FIXTURE.iterdir()}
    expected_entries = {"Main.hx", "compile.hxml"}
    if fixture_entries != expected_entries:
        raise AssertionError(
            "portable Sys fixture source closure changed: "
            f"expected={sorted(expected_entries)!r} actual={sorted(fixture_entries)!r}"
        )

    fixture_path = FIXTURE / "Main.hx"
    fixture_bytes = fixture_path.read_bytes()
    actual_sha256 = hashlib.sha256(fixture_bytes).hexdigest()
    if actual_sha256 != EXPECTED_MAIN_SHA256:
        raise AssertionError(
            "portable Sys Main.hx changed without review: "
            f"expected={EXPECTED_MAIN_SHA256} actual={actual_sha256}"
        )

    isolated_source = temp_root / "fixture-source"
    isolated_source.mkdir()
    isolated_path = isolated_source / "Main.hx"
    isolated_path.write_bytes(fixture_bytes)
    return isolated_source


def assert_compiler_source_origins(haxe_result: subprocess.CompletedProcess[str], expected_main: Path) -> None:
    """Require the real Haxe compiler to report the validated root module and target Sys override.

    Why
    ---
    A library can add a classpath after the fixture path. Argument inspection alone cannot prove
    which root-package `Main` or target `Sys` module the compiler selected.

    What
    ----
    The verbose compiler transcript must name exactly the copied `Main.hx` and the Rust std override.

    How
    ---
    Haxe reports each parsed module as an absolute path. Real-path normalization removes harmless
    path spelling differences before exact source-origin comparison.
    """
    compiler_output = "\n".join(part for part in (haxe_result.stdout, haxe_result.stderr) if part)
    parsed_sources = [
        Path(match.group(1)).resolve()
        for match in re.finditer(r"^Parsed (.+)$", compiler_output, flags=re.MULTILINE)
    ]
    expected_main = expected_main.resolve()
    main_sources = [path for path in parsed_sources if path.name == "Main.hx"]
    if main_sources != [expected_main]:
        raise AssertionError(
            "portable Sys compiler selected an unexpected Main.hx: "
            f"expected={[str(expected_main)]!r} actual={[str(path) for path in main_sources]!r}"
        )

    expected_sys = (ROOT / "std" / "rust" / "_std" / "Sys.hx").resolve()
    if expected_sys not in parsed_sources:
        raise AssertionError(f"portable Sys compiler did not select the Rust std override: {expected_sys}")
    actual_sys_sha256 = hashlib.sha256(expected_sys.read_bytes()).hexdigest()
    if actual_sys_sha256 != EXPECTED_SYS_HX_SHA256:
        raise AssertionError(
            "portable Sys target adapter changed without review: "
            f"expected={EXPECTED_SYS_HX_SHA256} actual={actual_sys_sha256}"
        )


def prepare_reviewed_lock(generated: Path) -> None:
    """Install the reviewed dependency solution under the generated crate's exact package name.

    Why
    ---
    Cargo creates or updates a lockfile during metadata and build commands. That would change the
    executable tree after its first digest and could silently select newer dependency code.

    What
    ----
    The generated evidence crate receives the repository's reviewed portable lockfile, with only
    the root package name changed from the baseline fixture name to this contract's package name.

    How
    ---
    Exact source bytes and a one-occurrence replacement make the transformation closed and
    reviewable. Later Cargo commands use `--locked`, so they cannot rewrite the selected graph.
    """
    reviewed_lock = (
        ROOT
        / "test"
        / "compatibility-baselines"
        / "fresh-cargo-resolution"
        / "portable"
        / "Cargo.lock"
    )
    reviewed_lock_bytes = reviewed_lock.read_bytes()
    actual_sha256 = hashlib.sha256(reviewed_lock_bytes).hexdigest()
    expected_sha256 = reviewed_lock_sha256()
    if actual_sha256 != expected_sha256:
        raise AssertionError(
            "portable Sys reviewed Cargo.lock changed: "
            f"expected={expected_sha256} actual={actual_sha256}"
        )
    baseline_name = b'name = "hx_app"\n'
    generated_name = b'name = "portable_sys_failure_contract"\n'
    if reviewed_lock_bytes.count(baseline_name) != 1:
        raise AssertionError("portable Sys reviewed Cargo.lock has an unexpected root package identity")
    generated_lock_bytes = reviewed_lock_bytes.replace(baseline_name, generated_name)
    (generated / "Cargo.lock").write_bytes(generated_lock_bytes)


def reviewed_lock_sha256() -> str:
    """Read the portable lock digest from the reviewed baseline authority.

    Why
    ---
    The fresh-resolution manifest already owns the admitted lock digest. Copying that digest into
    this runtime harness makes an intentional baseline admission fail until two files are edited.

    What
    ----
    Return the one validated `lockSha256` value for the `portable` resolution case.

    How
    ---
    Parse the tracked JSON boundary, require a list of typed case records, select exactly one
    portable entry, and accept only the lowercase 64-character SHA-256 grammar.
    """
    manifest_path = (
        ROOT
        / "test"
        / "compatibility-baselines"
        / "fresh-cargo-resolution"
        / "manifest.json"
    )
    try:
        manifest = json.loads(manifest_path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise AssertionError(f"portable Sys reviewed graph manifest is unreadable: {error}") from error
    if not isinstance(manifest, dict) or not isinstance(manifest.get("cases"), list):
        raise AssertionError("portable Sys reviewed graph manifest has no typed cases list")
    cases = manifest["cases"]
    if not all(isinstance(entry, dict) for entry in cases):
        raise AssertionError("portable Sys reviewed graph manifest contains a malformed case")
    portable_cases = [entry for entry in cases if entry.get("id") == "portable"]
    if len(portable_cases) != 1:
        raise AssertionError("portable Sys reviewed graph manifest must contain one portable case")
    digest = portable_cases[0].get("lockSha256")
    if not isinstance(digest, str) or re.fullmatch(r"[0-9a-f]{64}", digest) is None:
        raise AssertionError("portable Sys reviewed graph manifest has an invalid portable lock digest")
    return digest


def canonical_generated_envelope_sha256(generated: Path) -> str:
    """Hash every path and byte that Cargo can consume from the generated crate.

    Why
    ---
    A valid `hxrt` dependency edge does not prove that a generated call site reaches the reviewed
    runtime function. A same-path adapter could instead emit a direct failure with the accepted
    transcript while other operations keep `hxrt` present in the package graph.

    What
    ----
    The envelope covers the root manifest, reviewed lock, all generated Rust, the complete copied
    `hxrt` package, and generator metadata. Any added, removed, renamed, or changed file changes the
    digest. Symlinks and special filesystem entries are rejected rather than followed.

    How
    ---
    Sorted POSIX relative paths and exact file bytes are length-delimited before hashing. This makes
    path/content boundaries unambiguous and keeps the digest independent of temporary directories.
    """
    if generated.is_symlink() or not generated.is_dir():
        raise AssertionError(f"portable Sys generated crate root is not a real directory: {generated}")
    files: list[Path] = []
    for entry in generated.rglob("*"):
        relative = entry.relative_to(generated)
        if entry.is_symlink():
            raise AssertionError(f"portable Sys generated crate contains a symlink: {relative.as_posix()}")
        if entry.is_dir():
            continue
        if not entry.is_file():
            raise AssertionError(
                f"portable Sys generated crate contains a non-file input: {relative.as_posix()}"
            )
        files.append(relative)

    digest = hashlib.sha256(b"reflaxe.rust generated executable envelope v1\0")
    for relative in sorted(files, key=lambda path: path.as_posix()):
        path_bytes = relative.as_posix().encode("utf-8")
        contents = (generated / relative).read_bytes()
        digest.update(len(path_bytes).to_bytes(8, "big"))
        digest.update(path_bytes)
        digest.update(len(contents).to_bytes(8, "big"))
        digest.update(contents)
    return digest.hexdigest()


def assert_generated_executable_origin(generated: Path) -> None:
    actual_sha256 = canonical_generated_envelope_sha256(generated)
    if actual_sha256 != EXPECTED_GENERATED_ENVELOPE_SHA256:
        raise AssertionError(
            "portable Sys generated executable envelope changed: "
            f"expected={EXPECTED_GENERATED_ENVELOPE_SHA256} actual={actual_sha256}"
        )


def isolated_cargo_environment(
    source_environment: Mapping[str, str], cargo_home: Path, target: Path
) -> dict[str, str]:
    """Create the complete environment shared by Cargo metadata and build.

    Why
    ---
    Cargo accepts source replacements and build changes from `CARGO_*`, `RUSTFLAGS`, wrappers, and
    the caller's Cargo home. A replacement dependency can run before `Main` and forge every accepted
    transcript without changing the reviewed lock or generated crate.

    What
    ----
    Only operating-system, network, certificate, and rustup discovery values cross the boundary.
    Cargo home and target paths are replaced with fresh runner-owned directories. No caller Cargo,
    rustc, wrapper, or compiler-flag override survives.

    How
    ---
    An allowlist constructs a new mapping rather than trying to enumerate every unsafe Cargo key.
    Both metadata and build receive the same immutable mapping.
    """
    environment = {
        name: source_environment[name]
        for name in CARGO_ENVIRONMENT_PASSTHROUGH
        if name in source_environment
    }
    environment["CARGO_HOME"] = str(cargo_home)
    environment["CARGO_TARGET_DIR"] = str(target)
    environment["CARGO_TERM_COLOR"] = "never"
    return environment


def assert_no_ambient_cargo_config(generated: Path, cargo_home: Path) -> None:
    """Reject Cargo configuration outside the hashed generated crate.

    Cargo searches its current directory, every ancestor, and Cargo home for configuration. The
    runner owns an empty Cargo home, and this check fails if a temporary-directory ancestor could
    contribute `.cargo/config` or `.cargo/config.toml` before Cargo starts.
    """
    if generated.is_symlink() or cargo_home.is_symlink():
        raise AssertionError("portable Sys generated or Cargo-home path is a symlink")
    generated = generated.resolve(strict=True)
    cargo_home = cargo_home.resolve(strict=True)
    if not cargo_home.is_dir() or any(cargo_home.iterdir()):
        raise AssertionError(f"portable Sys Cargo home is not a fresh real directory: {cargo_home}")
    for directory in (generated, *generated.parents):
        for filename in ("config", "config.toml"):
            candidate = directory / ".cargo" / filename
            if candidate.exists() or candidate.is_symlink():
                raise AssertionError(f"portable Sys found ambient Cargo configuration: {candidate}")


def expected_lock_packages(generated: Path) -> set[tuple[str, str, str | None]]:
    lock = tomllib.loads((generated / "Cargo.lock").read_text(encoding="utf-8"))
    packages = lock.get("package")
    if not isinstance(packages, list):
        raise AssertionError("portable Sys reviewed Cargo.lock has no package list")
    expected: set[tuple[str, str, str | None]] = set()
    for package in packages:
        if not isinstance(package, dict):
            raise AssertionError("portable Sys reviewed Cargo.lock contains a malformed package")
        name = package.get("name")
        version = package.get("version")
        source = package.get("source")
        if not isinstance(name, str) or not isinstance(version, str):
            raise AssertionError("portable Sys reviewed Cargo.lock contains an untyped package identity")
        if source is not None and not isinstance(source, str):
            raise AssertionError("portable Sys reviewed Cargo.lock contains an untyped package source")
        identity = (name, version, source)
        if identity in expected:
            raise AssertionError(f"portable Sys reviewed Cargo.lock repeats package {identity!r}")
        expected.add(identity)
    return expected


def assert_runtime_and_cargo_origin(
    generated: Path, cargo_home: Path, cargo_environment: dict[str, str]
) -> None:
    local_runtime_source = ROOT / "runtime" / "hxrt" / "src" / "sys.rs"
    generated_runtime_source = generated / "hxrt" / "src" / "sys.rs"
    for label, source in (
        ("reviewed", local_runtime_source),
        ("generated", generated_runtime_source),
    ):
        if not source.is_file():
            raise AssertionError(f"portable Sys {label} runtime source is missing: {source}")
        actual_sha256 = hashlib.sha256(source.read_bytes()).hexdigest()
        if actual_sha256 != EXPECTED_SYS_RS_SHA256:
            raise AssertionError(
                f"portable Sys {label} runtime source changed: "
                f"expected={EXPECTED_SYS_RS_SHA256} actual={actual_sha256}"
            )

    runtime_source = local_runtime_source.read_text(encoding="utf-8")
    for banned in (r"\.unwrap\(", r"\.ok\(\)"):
        if re.search(banned, runtime_source):
            raise AssertionError(f"portable Sys runtime contains a normal-failure bypass matching {banned}")

    metadata_result = run_checked(
        [
            "cargo",
            "metadata",
            "--locked",
            "--format-version",
            "1",
            "--manifest-path",
            str(generated / "Cargo.toml"),
        ],
        cwd=generated,
        env=cargo_environment,
    )
    metadata = json.loads(metadata_result.stdout)
    if Path(metadata["workspace_root"]).resolve() != generated.resolve():
        raise AssertionError("portable Sys generated package is not its own Cargo workspace root")

    expected_root_manifest = (generated / "Cargo.toml").resolve()
    expected_hxrt_manifest = (generated / "hxrt" / "Cargo.toml").resolve()
    expected_path_manifests = {expected_root_manifest, expected_hxrt_manifest}
    path_packages = [package for package in metadata["packages"] if package["source"] is None]
    actual_path_manifests = {Path(package["manifest_path"]).resolve() for package in path_packages}
    if actual_path_manifests != expected_path_manifests:
        raise AssertionError(
            "portable Sys Cargo metadata resolved unexpected path packages: "
            f"expected={sorted(map(str, expected_path_manifests))!r} "
            f"actual={sorted(map(str, actual_path_manifests))!r}"
        )

    expected_packages = expected_lock_packages(generated)
    actual_metadata_packages = {
        (package["name"], package["version"], package["source"])
        for package in metadata["packages"]
    }
    if actual_metadata_packages != expected_packages:
        raise AssertionError(
            "portable Sys Cargo metadata package set differs from the reviewed lock: "
            f"missing={sorted(expected_packages - actual_metadata_packages)!r} "
            f"extra={sorted(actual_metadata_packages - expected_packages)!r}"
        )

    registry_source_root = (cargo_home / "registry" / "src").resolve()
    for package in metadata["packages"]:
        if package["source"] is None:
            continue
        manifest_path = Path(package["manifest_path"]).resolve()
        if not manifest_path.is_relative_to(registry_source_root):
            raise AssertionError(
                "portable Sys Cargo metadata resolved a registry package outside the fresh Cargo home: "
                f"{manifest_path}"
            )

    hxrt_packages = [
        package
        for package in metadata["packages"]
        if package["name"] == "hxrt" and Path(package["manifest_path"]).resolve() == expected_hxrt_manifest
    ]
    if len(hxrt_packages) != 1:
        raise AssertionError(
            "portable Sys Cargo metadata did not resolve exactly the generated hxrt manifest: "
            f"expected={expected_hxrt_manifest} matches={len(hxrt_packages)}"
        )

    root_id = metadata["resolve"]["root"]
    root_nodes = [node for node in metadata["resolve"]["nodes"] if node["id"] == root_id]
    if len(root_nodes) != 1 or not any(
        dependency["name"] == "hxrt" and dependency["pkg"] == hxrt_packages[0]["id"]
        for dependency in root_nodes[0]["deps"]
    ):
        raise AssertionError("portable Sys generated crate does not resolve its hxrt dependency to the reviewed copy")


def assert_cargo_environment_isolation() -> int:
    inherited_home_value = os.environ.get("CARGO_HOME")
    if inherited_home_value is None:
        raise AssertionError("Cargo isolation control requires an inherited CARGO_HOME")
    inherited_home = Path(inherited_home_value)
    config = inherited_home / "config.toml"
    if not config.is_file() or "paths =" not in config.read_text(encoding="utf-8"):
        raise AssertionError("Cargo isolation control requires an inherited path-override config")
    for required_override in ("CARGO_SOURCE_CRATES_IO_REPLACE_WITH", "CARGO_SOURCE_FORGED_DIRECTORY", "RUSTFLAGS"):
        if required_override not in os.environ:
            raise AssertionError(f"Cargo isolation control requires inherited {required_override}")

    with tempfile.TemporaryDirectory(prefix="reflaxe-rust-cargo-isolation-") as temporary:
        temp_root = canonical_temporary_root(temporary)
        generated = temp_root / "generated"
        cargo_home = temp_root / "cargo-home"
        target = temp_root / "target"
        generated.mkdir()
        cargo_home.mkdir()
        assert_no_ambient_cargo_config(generated, cargo_home)
        environment = isolated_cargo_environment(os.environ, cargo_home, target)
        if environment["CARGO_HOME"] == str(inherited_home):
            raise AssertionError("portable Sys Cargo isolation retained the caller's Cargo home")
        for rejected in (
            "CARGO_SOURCE_CRATES_IO_REPLACE_WITH",
            "CARGO_SOURCE_FORGED_DIRECTORY",
            "RUSTFLAGS",
        ):
            if rejected in environment:
                raise AssertionError(f"portable Sys Cargo isolation retained {rejected}")
    print("[portable-sys-failures] Cargo environment isolated")
    return 0


def assert_cargo_physical_ancestry() -> int:
    inherited_tmpdir = os.environ.get("TMPDIR")
    if inherited_tmpdir is None or not Path(inherited_tmpdir).is_symlink():
        raise AssertionError("physical Cargo ancestry control requires a symlinked TMPDIR")
    with tempfile.TemporaryDirectory(prefix="reflaxe-rust-cargo-ancestry-") as temporary:
        temp_root = canonical_temporary_root(temporary)
        generated = temp_root / "generated"
        cargo_home = temp_root / "cargo-home"
        generated.mkdir()
        cargo_home.mkdir()
        try:
            assert_no_ambient_cargo_config(generated, cargo_home)
        except AssertionError as error:
            if "ambient Cargo configuration" not in str(error):
                raise
        else:
            raise AssertionError("portable Sys missed physical-ancestor Cargo configuration")
    print("[portable-sys-failures] physical Cargo ancestry rejected")
    return 0


def main() -> int:
    if os.name != "posix":
        raise AssertionError(
            "portable Sys failure evidence is authoritative only on the POSIX lane; "
            "a skipped descriptor matrix cannot count as operation proof"
        )

    with tempfile.TemporaryDirectory(prefix="reflaxe-rust-portable-sys-") as temporary:
        temp_root = canonical_temporary_root(temporary)
        generated = temp_root / "generated"
        target = temp_root / "target"
        cargo_home = temp_root / "cargo-home"
        cargo_home.mkdir()
        fixture_source = prepare_fixture_source(temp_root)
        haxe_command = project_haxe_command(ROOT, [
            "-v",
            "-lib",
            "reflaxe.rust",
            "-D",
            "reflaxe_rust_profile=portable",
            "-D",
            "reflaxe_rust_strict_examples",
            "-D",
            "rust_no_build",
            "-D",
            "rust_crate=portable_sys_failure_contract",
            "-D",
            f"rust_output={generated}",
            "-cp",
            str(fixture_source),
            "-main",
            "Main",
        ])
        haxe_result = run_checked(haxe_command, cwd=ROOT)
        assert_compiler_source_origins(haxe_result, fixture_source / "Main.hx")
        prepare_reviewed_lock(generated)
        assert_generated_executable_origin(generated)
        assert_no_ambient_cargo_config(generated, cargo_home)
        cargo_env = isolated_cargo_environment(os.environ, cargo_home, target)
        assert_runtime_and_cargo_origin(generated, cargo_home, cargo_env)

        run_checked(
            ["cargo", "build", "-q", "--locked", "--manifest-path", str(generated / "Cargo.toml")],
            cwd=generated,
            env=cargo_env,
        )
        assert_generated_executable_origin(generated)

        executable = target / "debug" / ("portable_sys_failure_contract.exe" if os.name == "nt" else "portable_sys_failure_contract")
        if not executable.is_file():
            raise AssertionError(f"generated failure-contract executable is missing: {executable}")

        observer_controls = subprocess.run(
            [str(executable), "observer-controls"], stdout=subprocess.PIPE, stderr=subprocess.PIPE
        )
        assert_process(
            "portable observer controls",
            observer_controls,
            "classifier_custom=io_custom\n"
            "classifier_custom_continued=true\n"
            "classifier_blocked=wrong_io_error\n"
            "classifier_blocked_continued=true\n"
            "classifier_overflow=wrong_io_error\n"
            "classifier_overflow_continued=true\n"
            "classifier_outside_bounds=wrong_io_error\n"
            "classifier_outside_bounds_continued=true\n"
            "catch_no_throw=not_caught\n"
            "catch_no_throw_continued=true\n"
            "catch_custom=io_custom\n"
            "catch_custom_continued=true\n"
            "catch_outside_bounds=wrong_io_error\n"
            "catch_outside_bounds_continued=true\n"
            "catch_dynamic=wrong_error\n"
            "catch_dynamic_continued=true\n",
            "",
        )

        cpu = subprocess.run([str(executable), "cpu-time"], stdout=subprocess.PIPE, stderr=subprocess.PIPE)
        assert_process("cpu-time disposition", cpu, "cpu_time=experimental\ncpu_time_continued=true\n", "")

        missing_executable = temp_root / "missing" / "executable"
        missing_command = subprocess.run(
            [str(executable), "missing-command", str(missing_executable)],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        assert_process(
            "missing direct command",
            missing_command,
            "missing_direct_command=caught\nmissing_direct_command_continued=true\n",
            "",
        )

        invalid_env = subprocess.run(
            [str(executable), "invalid-env"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        assert_process(
            "invalid environment name",
            invalid_env,
            "invalid_get_env=caught\ninvalid_get_env_continued=true\n"
            "invalid_put_env=caught\ninvalid_put_env_continued=true\n"
            "invalid_put_env_value=caught\ninvalid_put_env_value_continued=true\n",
            "",
        )

        missing_cwd = temp_root / "missing" / "cwd"
        invalid_cwd = subprocess.run(
            [str(executable), "invalid-set-cwd", str(missing_cwd)],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        assert_process(
            "invalid setCwd",
            invalid_cwd,
            "set_cwd=caught\nset_cwd_unchanged=true\nset_cwd_continued=true\n",
            "",
        )

        assert_process(
            "broken stdout writeBytes",
            run_with_closed_pipe(executable, "broken-stdout-write-bytes", "stdout"),
            "",
            "broken_stdout_write_bytes=io_custom\nbroken_stdout_write_bytes_continued=true\n",
        )
        assert_process(
            "broken Sys.print",
            run_with_closed_pipe(executable, "broken-sys-print", "stdout"),
            "",
            "broken_sys_print=io_custom\nbroken_sys_print_continued=true\n",
        )
        assert_process(
            "broken stderr writeBytes",
            run_with_closed_pipe(executable, "broken-stderr-write-bytes", "stderr"),
            "broken_stderr_write_bytes=io_custom\nbroken_stderr_write_bytes_continued=true\n",
            "",
        )

        invalid_stdin_fd = os.open(os.path.abspath(os.sep), os.O_RDONLY)
        try:
            invalid_stdin = subprocess.Popen(
                [str(executable), "stdin-error"],
                stdin=invalid_stdin_fd,
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
            )
            invalid_stdout, invalid_stderr = invalid_stdin.communicate(timeout=30)
            invalid_result = subprocess.CompletedProcess(
                invalid_stdin.args, invalid_stdin.returncode, invalid_stdout, invalid_stderr
            )
        finally:
            os.close(invalid_stdin_fd)
        assert_process(
            "invalid stdin",
            invalid_result,
            "stdin_error=io_custom\nstdin_error_continued=true\n",
            "",
        )

        eof = subprocess.run(
            [str(executable), "stdin-eof"],
            stdin=subprocess.DEVNULL,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
        )
        assert_process("stdin EOF", eof, "stdin_eof=eof\nstdin_eof_continued=true\n", "")

    print("[portable-sys-failures] OK")
    return 0


if __name__ == "__main__":
    try:
        if sys.argv[1:] == ["--assert-cargo-environment-isolation"]:
            raise SystemExit(assert_cargo_environment_isolation())
        if sys.argv[1:] == ["--assert-cargo-physical-ancestry"]:
            raise SystemExit(assert_cargo_physical_ancestry())
        if sys.argv[1:]:
            raise AssertionError(f"unknown portable Sys failure-contract arguments: {sys.argv[1:]!r}")
        raise SystemExit(main())
    except (AssertionError, subprocess.TimeoutExpired) as error:
        print(f"[portable-sys-failures] ERROR: {error}", file=sys.stderr)
        raise SystemExit(1)
