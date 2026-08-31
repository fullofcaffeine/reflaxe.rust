# Support-crate publication execution-closure disposition

This document reconciles Oracle request
`orq_20260831T045723Z_fba7f6bd`. The Oracle response reviewed exact commit
`47d579c1f46767672d595a1d92d3817ee3a25f0b`. ChatGPT GPT-5.6 Pro produced
the response. The local processor is `gpt-5.6-sol` with `xhigh` reasoning, as
required by the request ledger.

## Local baseline

Commit `47d579c1` contains the last completed correction. It rejects Rust
keywords and implicit roots such as `std`, `core`, `alloc`, and `test` when
they are used as Cargo dependency keys. Its focused support boundary tests,
the complete 40-stage repository harness, and the unchanged `codex-hxrust`
consumer all passed before this review.

The local review started from a provisional approval because those checks were
green. It then reproduced each new material claim against the exact checkout.
The publication bead stays open until the corrected commit passes broad checks
and receives a fresh Oracle review.

## Oracle claim matrix

| Oracle claim | Disposition | Local evidence and consequence |
| --- | --- | --- |
| Cargo can auto-discover support binaries. | Retained; locally corrected | The canonical support manifest did not set `autobins = false`. A contract fixture containing both `src/main.rs` and `src/bin/tool.rs` failed first because Cargo exposed them as targets. The renderer now disables binary, example, integration-test, and benchmark auto-discovery. Cargo metadata reports exactly one support library target, and deleting only `autobins = false` makes the observer discover a binary again. The focused test passes. |
| The Rust root namespace omits generated and extra modules. | Retained; locally corrected | Four generated-module cases and two extra-source cases reached native source admission instead of the Cargo identity diagnostic. The compiler now initializes source ownership, freezes emitted class/enum modules, and collects both extra-source paths before helper lookup. Namespace validation and root emission consume those same request-local arrays. The six cases now reject with `HXRS-CARGO-CRATE-IDENTITY-CONFLICT` before source admission. |
| Published support crates lack effective Cargo and rustc input closure. | Retained; locally corrected | The compiler now validates the candidate support workspace before public output registration. It uses exact Cargo and rustc executables, an empty Cargo home, offline and locked resolution, an explicit target, and warnings as errors. Support dependencies come only from package-owned, digest-checked files. Compiler-rendered manifests expose one library and no build script, procedural macro, native `links` value, registry source, or dependency edge. Rustc dependency files must name only inputs in the private workspace. Relative and absolute `#[path]`, `include!`, `include_bytes!`, and macro-computed external inputs all reject before output. |
| The warm-output phrase “all prior bytes” is too broad. | Retained | The helper intentionally normalizes only `_GeneratedFiles.json` fields `id` and `wasCached`. The accurate claim is that every stable compiler-owned path, mode, and content byte is preserved. Tests must continue to assert that these are the only normalized fields. |

## Integrated conclusion

Decision for reviewed commit `47d579c1`: **changes requested**. Do not close
`haxe_rust-n3t8.1` yet.

The local correction now implements the Stage-5 prepublication authority. One
request-local execution plan binds the admitted bytes, compiler-rendered
manifests, private lock, package-governed dependency bytes, Cargo and rustc
identity, target, and features. It validates a private prospective workspace
before Reflaxe registers public output.

The compiler now rejects support metadata unless `rust_no_build` or
`rust_codegen_only` disables its normal ambient Cargo launch. The generated
project remains normal Cargo output. A person can later edit that output or run
a different Cargo toolchain, but that is an explicit operation outside the
compiler's prepublication decision. The support dependency graph still uses
only published relative paths, so a later normal build cannot resolve a
different support dependency from a registry. The output directory remains a
trusted, compiler-owned boundary.

The simplest safe design has one execution plan and one root namespace plan.
It must not add a second output writer, reopen authored support paths, infer
Rust semantics with regular expressions, or allow an unchecked fallback for
support metadata.

## Verification and unresolved gaps

Checks actually run during reconciliation:

- Target-discovery red: the exact fixture failed because the manifest lacked
  `autobins = false`.
- Target-discovery green: Cargo metadata reports only the support library;
  removing the flag makes the mutation observer discover a binary.
- Namespace red: generated flat, nested-root, nested-alias, metadata-extra, and
  define-extra cases reached source admission.
- Namespace green: all six cases reject with the stable Cargo identity
  diagnostic before source admission.
- Execution-closure red: an admitted external `#[path]` input published
  successfully before the correction.
- Execution-closure green: relative and absolute `#[path]`, `include!`,
  `include_bytes!`, and macro-computed external inputs all stop before output.
- Dependency closure green: only the exact package-owned `cfg-if` 1.0.4 files
  are admitted. Wrong versions, features, default-feature policy, and all other
  packages preserve the last accepted warm output.
- Tool closure green: a hostile ambient `RUSTC_WRAPPER` does not run. The
  execution record contains the selected target, exact Cargo and rustc versions
  and hashes, private-lock hash, package list, and rustc inputs.
- Ambient execution red then green: support metadata initially reached the
  normal post-generation Cargo path. It now requires `rust_no_build` or
  `rust_codegen_only` before the native helper can run.
- Focused matrix: the support boundary passes 25 of 25 tests. The native runner
  passes 12 of 12 tests, and the admission helper passes 21 of 21 tests.

Oracle did not run repository commands. The earlier full harness and consumer
passes prove commit `47d579c1`, not the uncommitted corrections. The complete
harness, packaged consumer, and fresh exact-commit Oracle review must run again
before closure.
