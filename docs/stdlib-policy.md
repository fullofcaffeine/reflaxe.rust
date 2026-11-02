# Stdlib Parity Policy

This document defines how `reflaxe.rust` tracks stdlib parity and provenance.

## Scope of parity

Portable stdlib parity targets the upstream, cross-target Haxe stdlib surface.

In scope:

- `Std`, `StringTools`, `Date`, `haxe.*`, `sys.*`, and other cross-target std APIs.

Out of scope for parity accounting (target-specific namespaces):

- `cpp.*`, `cs.*`, `java.*`, `jvm.*`, `js.*`, `lua.*`, `php.*`, `python.*`, `hl.*`, `neko.*`.
- `rust.*` (Rust-native extension surface in this backend).

## Family governance vs user idiom package

Rust follows a two-layer model:

1. `reflaxe.family.std`
   - Governance/spec/conformance assets shared across backends.
2. `reflaxe.std`
   - User-facing portable idiom package.
   - V1 starts with `Option` / `Result`.
   - Future growth should add portable idioms only when semantics stay explicit and testable across
     backends.

Contract rule:

- portable semantics are owned by family governance assets plus conformance fixtures.
- native target facades (`rust.*`, `go.*`, `elixir.*`, etc.) stay backend-local and are not
  silently substituted for portable APIs.
- backend-local lowering may optimize portable APIs into native representations when semantics
  match, but that is implementation strategy, not package-boundary blur.

Current Rust-local posture:

- Rust implements the first adoption slice (`Option` / `Result`) and emits family pin/report
  evidence for it.
- Rust does not claim to host or publish the standalone `reflaxe.std` package from this repo, and
  this haxelib does not currently ship the canonical `reflaxe.std` Haxe module definitions.
- Broader portable idiom expansion should wait for family-governed cross-backend rollout, not grow
  opportunistically inside `haxe.rust`.
- The active package extraction tracker is `docs/reflaxe-std-package-extraction-tracker.md`; keep
  public guidance aligned with its install, adapter, and conformance gates.

## Override model

- Upstream-colliding Rust std override sources live under `std/rust/_std/**/*.hx`.
- Reflaxe build turns those source files into packaged `src/**/*.cross.hx` files, preserving
  target-conditional packaged behavior without checking generated package mirrors into source.
- Source checkout tests/examples must put `std/rust/_std` on the initial Haxe classpath. Late macro
  injection is not a substitute because upstream-colliding modules can be typed before target init.
- Compiler policies that need to distinguish framework std/support code from user code should use
  Haxe/Reflaxe typed module metadata for module identity and filesystem roots only for source
  ownership.

## Provenance governance

Tracked artifacts:

- `docs/portable-stdlib-allowlist.json`
  - Canonical portable-stdlib scope artifact:
    - excluded target-specific namespace prefixes
    - deterministic Tier1 upstream sweep module list
- `docs/portable-stdlib-candidates.json`
  - Deterministic audit report of upstream importable modules in portable scope vs Tier2 coverage.
- `docs/portable-stdlib-candidates.md`
  - Human-readable summary of `portable-stdlib-candidates.json` for parity planning.
- `docs/portable-stdlib-parity-backlog.md`
  - Audit-cycle tracker and closure notes for candidate-gap promotion work.
- `test/upstream_std_modules.txt`
  - Tier1 upstream sweep module list (PR/harness default).
- `test/upstream_std_modules_tier2.txt`
  - Tier2 upstream sweep module list for broader parity checks outside PR-critical loops.
- `test/upstream_std_modules_tier2_extras.txt`
  - Tier2 extras list merged with Tier1 to deterministically produce `test/upstream_std_modules_tier2.txt`.
- `docs/stdlib-provenance-ledger.json`
  - Ledger for all tracked `std/rust/_std/**/*.hx` source override files.
  - Records whether each file is an upstream sync or a repo-authored override.
- `family/family_std_pin.json`
  - Pin file for the in-repo `reflaxe.family.std` bootstrap snapshot consumed by this repo.
- `family/reflaxe.family.std/**`
  - Family-shared portable contract artifacts (allowlist, conformance, semantics spec, mapping contract).
- `test/portable_allowlist.json`
  - Canonical tiered portable-contract allowlist synchronized with
    `family/reflaxe.family.std/allowlists/portable_allowlist.v1.json`.
- `test/portable_conformance_tier1.json`
  - Canonical Tier1 module→semantic fixture mapping synchronized with
    `family/reflaxe.family.std/conformance/tier1/portable_conformance_tier1.v1.json`.
- `docs/portable-semantics-v1.md`
  - Canonical portable semantics contract synchronized with
    `family/reflaxe.family.std/contracts/portable-semantics/v1.md`.
- `docs/portable-module-mapping-contract.md`
  - Canonical portable module ownership map synchronized with
    `family/reflaxe.family.std/docs/module-mapping-contract.v1.md`.

CI/guard scripts:

- `scripts/ci/upstream-stdlib-boundary-check.js`
  - Enforces `vendor/haxe/**` remains untracked.
  - Restricts checked-in std override file types under `std/`.
- `scripts/ci/stdlib-provenance-ledger-check.js`
  - Enforces ledger coverage and stale-entry detection for tracked `_std` source override files.
  - Enforces Tier2 upstream sweep coverage for every ledger-derived import module.
  - Requires explicit `tier2SweepExcludeReason` on ledger entries that intentionally do not
    map to importable upstream modules (for example boundary alias modules).
- `scripts/ci/portable-stdlib-allowlist-check.js`
  - Enforces allowlist invariants:
    - sorted/unique exclude prefixes and Tier1 module list
    - Tier1 modules do not use excluded target prefixes
    - Tier1 list stays in sync with `test/upstream_std_modules.txt` (content + order)
    - Tier2 list is sorted/unique, stays within portable namespace scope, and matches deterministic
      `sort(unique(Tier1 + Tier2 extras))`
- `scripts/ci/audit-upstream-stdlib-candidates.js`
  - Scans `vendor/haxe/std` to compute upstream importable portable-scope modules.
  - Emits deterministic candidate artifacts and validates them via `--check`.
  - Candidate scan is broad by design (including compile-time/tooling modules) and serves as the
    authoritative source for parity-gap detection (`missingFromTier2`).
  - `--check` fallback behavior: if upstream std source discovery is unavailable (for example no
    vendored std and no Haxe binary on PATH), the guard reuses
    `docs/portable-stdlib-candidates.json`'s `upstreamImportableModules` and still verifies
    deterministic artifacts + Tier2 coverage. If allowlist scope/version drift is detected, it
    fails and requires a full `--write` regeneration with std source access.
- `scripts/ci/check-portable-stdlib-candidate-gap.js`
  - Enforces a hard parity-gap budget against `missingFromTier2` in
    `docs/portable-stdlib-candidates.json`.
  - Default budget is `0` (no uncovered candidates).
  - Optional override for planned transitions:
    `PORTABLE_STDLIB_CANDIDATE_GAP_MAX=<n>`.
- `tools/family_std_sync.py`
  - Verifies canonical Rust artifacts remain in sync with the family snapshot.
  - Generates deterministic dual-run artifacts in `test/.cache/family_std_dual_run_report.{json,md}`.

## Portable contract and native imports

Portable contract should remain reviewably portable.

- Importing native target modules in portable code emits a warning by default.
- Set `-D rust_portable_native_import_strict` to escalate native-import warnings to errors.
- Contract reports (`-D rust_contract_report`) include source-text native-import hits, user-source
  typed native usage (`nativeImportHitsTyped`), a portability marker, admitted portable facade
  surfaces, and selected native representation decisions.

## Runtime capability taxonomy (Rust -> family)

`HxrtFeatureAnalyzer` emits Rust runtime feature names that map to family capability groups:

- `core` -> `core`
- `io` -> `io`
- `fs` -> `fs`
- `process` -> `process`
- `thread` -> `thread`
- `net` -> `net`
- `ssl` -> `ssl`
- `json` -> `json`
- `db` -> `db`
- `date` -> `date`
- `async` -> `async`
- `async_tokio` -> `async_runtime_adapter` (tokio-specific adapter lane)

These mappings are reflected in deterministic runtime planning artifacts:

- `runtime_plan.json`
- `runtime_plan.md`

`runtime_plan.*` also includes a semantic runtime ledger. Cargo feature reasons explain which runtime
slice is selected; `runtimeRequirements` explains why source-visible semantics need runtime support,
and `fallbackSummary` reports whether that blocks no-hxrt eligibility. Representation-backed entries
are derived from the same typed decision used by lowering and reuse analysis; operation-only needs
such as reflection, exceptions, and platform abstraction remain separate semantic checks.

## PEM parser migration

The direct PEM parser migration is tracked in `haxe_rust-ddju`. Certificate order, key formats,
and catchable `haxe.io.Error.Custom` failures remain covered by runtime tests.

Malformed private-key errors retain the `Key.readPEM(private):` prefix. Input with no private key
still reports `Key.readPEM(private): no key found`. The maintained parser changes the detail text
after the prefix. For example, base64 failures now include `base64 decode error:`. Applications that
compare complete parser messages must account for this diagnostic change.

This parser change does not upgrade the native certificate loader or change trust-store selection.
The loader still brings in the deprecated parser indirectly. Removing that dependency remains open
until the trust-store migration is reviewed and validated.

## Validation workflow

- `npm run stdlib:sync:allowlist`
- `npm run stdlib:audit:candidates`
- `npm run stdlib:sync:tier2`
- `npm run guard:upstream-stdlib-boundary`
- `npm run guard:stdlib-ledger`
- `npm run guard:portable-stdlib-allowlist`
- `npm run guard:stdlib-candidates`
- `npm run guard:stdlib-candidate-gap`
- `bash test/run-upstream-stdlib-sweep.sh`
- `bash test/run-upstream-stdlib-sweep.sh --tier tier2`
- `npm run check:harness`
