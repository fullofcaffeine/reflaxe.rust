# Typed Rust support-crate facility

Status: source admission, private Cargo validation, and publication are implemented for Apple
Silicon macOS. The compiler publishes a support crate only after the selected Rust compiler checks
all source inputs for the selected target in an offline workspace.

A compile that uses `@:rustSupportCrate` must also set `-D rust_no_build` or
`-D rust_codegen_only`. The compiler rejects its normal ambient Cargo launch
before source admission. Private validation still compiles the complete support
workspace. Run the generated application workspace with Cargo as an explicit
later action.

The installed Haxelib package includes the reviewed Darwin ARM64 admission
helper. Linux, Windows, and Intel macOS stop before source admission. The
compiler does not use a pathname fallback.

## Why this facility exists

Generated application code can forbid all unsafe Rust:

```rust
#![forbid(unsafe_code)]
```

This rule also applies to files copied into the application with
`@:rustExtraSrc`. Therefore, a copied file cannot contain even one reviewed
`unsafe` block.

Cargo can compile a separate crate with a different unsafe-code policy. The
current `@:rustCargo({path: ...})` metadata can link such a crate. However, the
path is ambient input. haxe.rust does not copy, validate, hash, or package that
source.

The `@:rustSupportCrate` facility closes this gap in finite stages. It lets one
typed Haxe facade select one closed Rust library bundle. haxe.rust owns the
bundle's exact source bytes, generated location, Cargo connection, and content
identity.

This boundary does not prove that an unsafe operation is sound. The support
crate owner must still review its safety rules and test its public API.

## Intended Haxe surface

The metadata has exactly one object argument:

```haxe
@:rustSupportCrate({
  name: "native_page_size_support",
  sourceRoot: "native/native_page_size_support",
  unsafePolicy: "audited",
  targets: [
    "aarch64-apple-darwin",
    "x86_64-apple-darwin"
  ],
  dependencies: []
})
@:native("native_page_size_support::PageSize")
extern class PageSize {
  public static function current():rust.Result<Int, String>;
}
```

All five fields are required:

- `name` is one lowercase Rust crate identifier of at most 64 characters. It is also the Cargo package,
  dependency, import, and generated-directory name. Rust keywords and the
  backend-reserved crate roots `std`, `core`, and `alloc`, and Cargo's reserved
  package name `test` are not valid names.
- `sourceRoot` is one classpath-relative source directory. It cannot be an
  absolute path or contain empty, current-directory, or parent-directory
  segments. It must resolve through exactly one active Haxe class path. The
  compiler rejects missing or duplicate matches.
- `unsafePolicy` is `"forbid"` or `"audited"`. `"audited"` grants a separate
  crate permission to contain reviewed unsafe code. It is not a soundness
  certificate.
- `targets` is either exactly `["*"]` or a unique list of exact Cargo target
  names, including targets such as `thumbv8m.main-none-eabi` that contain a
  dotted architecture segment. A target-specific crate requires a matching
  `rust_target` define.
- `dependencies` is an explicit list, including `[]` when the crate has no
  direct dependency.

A direct dependency uses this closed form:

```haxe
{
  name: "cfg-if",
  version: "=1.0.4",
  defaultFeatures: false,
  features: []
}
```

The metadata grammar accepts only canonical `=major.minor.patch` versions. It rejects version
ranges, Git sources, paths, alternate registries, optional dependencies, and raw Cargo text.

The package policy currently admits only `cfg-if` version `=1.0.4`. It requires
`defaultFeatures: false` and an empty feature list. The compiler rejects all other support
dependencies before it changes generated output.

The metadata can appear only on an `extern class`. Its structural `@:native`
path must start with the same crate name. For example,
`native_page_size_support::PageSize` matches `name:
"native_page_size_support"`.

Several externs can repeat one identical declaration. The compiler will merge
only declarations that are exactly equal after normalization. It will not
combine different targets, dependencies, features, or unsafe policies.

## Closed source bundle

The source root is a Rust library bundle, not an arbitrary Cargo project:

```text
native/native_page_size_support/
├── Cargo.toml
└── src/
    ├── lib.rs
    ├── page_size.rs
    └── platform/
        └── mod.rs
```

The bundle admits:

- one required `Cargo.toml`.
- one required `src/lib.rs`.
- regular UTF-8 `.rs` files below `src/`.
- lowercase Rust identifier path segments.

The bundle rejects:

- symlinks and special files.
- `build.rs` and `Cargo.lock`.
- `.cargo`, nested manifests, and nested workspaces.
- binary, integration-test, example, and benchmark targets.
- non-Rust assets.
- hidden files and case-folded path collisions.
- byte-order marks, NUL bytes, invalid UTF-8, and non-canonical line endings.

The compiler must inspect file kinds without following links. Resolving a
symlink and checking the final path is not sufficient.

Typed Haxe metadata owns the Cargo manifest. haxe.rust renders the only
accepted `Cargo.toml` bytes. The checked-in manifest must match those bytes
exactly. This mirror keeps normal Cargo development possible without admitting
arbitrary manifest behavior.

The helper reads every candidate source byte in two complete passes. It compares
the two trees to detect a change during admission. Only the validated first copy
crosses the protocol boundary. The compiler validates that copy and stores it in
one immutable plan. The output code uses the plan and does not reopen the source
checkout.

## Generated project

The generated output has one application crate and one sibling directory for
support crates:

```text
out/
├── Cargo.toml
├── src/
│   └── main.rs
├── support-dependencies/
│   └── cfg-if-1.0.4/
│       ├── Cargo.toml
│       ├── LICENSE-MIT
│       └── src/lib.rs
└── support-crates/
    ├── execution.Cargo.lock
    ├── execution-plan.json
    ├── plan.json
    └── native_page_size_support/
        ├── Cargo.toml
        └── src/
            ├── lib.rs
            └── page_size.rs
```

The application crate receives `#![forbid(unsafe_code)]` automatically. The
caller does not need to specify `-D rust_forbid_unsafe`.

The support crate receives compiler-owned lint attributes for its selected
policy. An audited crate can contain bounded unsafe code. A forbidden crate
cannot.

The root Cargo manifest uses deterministic relative path dependencies. The application, support
crates, and governed dependencies are members of one workspace.

The compiler stores the private validation lock at `support-crates/execution.Cargo.lock`. A normal
Cargo command creates the project lock at the workspace root.

Reflaxe owns all generated support files in its normal generated-file list. A
later successful compile removes stale files that the earlier compile owned.
Semantic rejection happens before this writer changes public output.

This transaction covers compiler decisions. It does not claim an atomic
filesystem replacement during an I/O error or against a hostile output writer.
Treat the generated output directory as compiler-owned.

`support-crates/plan.json` uses schema version 2. It records support files, governed dependency
files, SHA-256 hashes, targets, and owning Haxe declarations. It contains no machine-local path.

Copied Rust source does not receive a false Haxe source map. The plan provides
source correlation from a Rust diagnostic to the owning Haxe declaration.

## Cargo compatibility rule

Opaque Cargo input cannot coexist with a compiler-owned support crate. When a
support crate is present, the compiler rejects:

- `rust_cargo_toml`.
- `rust_cargo_deps`.
- `rust_cargo_deps_file`.
- raw-string `@:rustCargo(...)`.

Structured `@:rustCargo({...})` remains possible after complete dependency-name
checks. Application, structured dependency, and support-crate names use one
closed Cargo name grammar. The compiler rejects names that Cargo could parse as
manifest syntax. It also rejects different names such as `foo-bar` and
`foo_bar` when they become the same Rust crate identifier. A dependency key
also cannot be a Rust keyword or the compiler/sysroot-owned root `std`, `core`,
`alloc`, or `test`. This prevents metadata from redirecting generated paths
such as `std::net` to a registry package selected with Cargo's `package` field.

For registry and structured application dependencies, the compiler writes the
normalized Rust identifier as the Cargo dependency key. It also writes the
authored registry package as an explicit `package` selector. This distinction
matters because a published Cargo package can declare a different Rust library
name. The generated key, not that upstream library name, is the exact identity
checked by the compiler and imported by generated Rust.

One identity map owns each generated Cargo namespace. The root map contains the
application package, active `hxrt`, structured dependencies, local support
crates, and implicit Rust roots. Each support map contains its registry
dependencies, all local support crates, and the same implicit roots. These
checks finish before the compiler starts the native
admission helper. A rejected warm request therefore keeps the last accepted
stable files and content digests unchanged.

## Private Cargo validation

The compiler creates an owner-only temporary workspace before it publishes support files. It copies
only the admitted support source and the governed dependency bytes into this workspace.

The compiler renders every Cargo manifest. Support dependencies use local paths to the copied
packages. Cargo receives an empty home directory and offline mode, so it cannot load registry data.

The compiler then applies these steps:

1. It creates one lockfile without network access.
2. It reads locked Cargo metadata and requires the exact declared package set.
3. It requires one library target for each package.
4. It rejects Cargo source fields, native `links` fields, and extra targets such as build scripts.
5. It checks the full workspace with `--all-targets`, offline mode, and warnings as errors.
6. It reads rustc dependency files and requires every source input to stay in the temporary workspace.

The last step catches external `#[path]` and `include!` inputs. It uses rustc's actual file list, not
a text search of the Rust source.

The compiler uses `rust_target` when that value is present. Otherwise, it uses the host target that
rustc reports. The execution record always contains the exact selected target.

The compiler records the exact Cargo and rustc versions and SHA-256 hashes. It checks these facts
again after compilation. The local-host model trusts processes that use the same operating-system account.

The compiler removes the temporary workspace before publication. It emits a path-free execution
record and the private lockfile only after all steps succeed.

The compiler does not start its normal post-generation Cargo command for a support request. The
request must select `rust_no_build` or `rust_codegen_only`. This rule prevents caller Cargo
configuration, wrappers, or environment values from becoming part of the compiler's support-code
decision after private validation. A later Cargo command is an explicit operation on the generated
project and its root lockfile.

## Ownership

The responsibilities remain separate:

- haxe.rust owns metadata parsing, source admission, deterministic planning,
  Cargo generation, target checks, generated replacement, hashes,
  diagnostics, package contents, and compiler-server isolation.
- The Haxe facade owner owns exact signatures and Rust path bindings. The
  facade cannot use `Dynamic`, `Any`, unchecked casts, or raw target bodies.
- The support-crate owner owns every unsafe block, its documented safety
  conditions, cleanup, thread behavior, and safe public Rust contract.
- The package-owned dependency policy owns the exact support dependency version, features, license,
  file sizes, and file hashes.
- A downstream product owns its protocol, paths, permissions, platform
  support, and end-to-end security claims.

A successful Cargo build proves that generated application code can call the
safe support API without an unsafe block. It does not prove operating-system
containment or the semantic soundness of the support implementation.

## Delivery stages

The feature has finite delivery stages. Stages 1 through 5 are implemented on Apple Silicon macOS:

1. Reserve and document the public metadata. Reject every typed declaration or
   field use. Haxe discards ordinary expression metadata that has no typed
   meaning, so expression metadata cannot request this facility and is not part
   of its placement grammar.
2. **Stage 2A:** Parse the exact declaration into an immutable request plan.
   Do not read the filesystem. Stop with the source-admission diagnostic.
3. **Stage 2B:** Admit exact source bytes with one package-owned native helper.
4. Publish exact plan bytes into one generated Cargo workspace.
5. Check targets, dependencies, unsafe policy, tool identity, and warm compiler behavior.
6. Complete package governance and the host package matrix. The Darwin ARM64
   packed-install tracer is implemented.
7. Release haxe.rust before a downstream product adopts the facility.

### What Stage 2A does

The compiler accepts the exact five-field object on an `extern class`. It
checks the crate name, logical source root, unsafe policy, targets, registry
dependencies, and matching `@:native` prefix.

The compiler normalizes target, dependency, and feature order. Therefore, two
declarations can use a different source order and still describe one request.
Every other value must be equal. The compiler rejects union-style merging.

Haxe can remove metadata from expression types after typing is complete. The
planner therefore runs in the final typing callback. It stores only normalized
request facts or one diagnostic. The later compile step clears those detached
records before it reports an error. This order keeps warm compiler requests
separate and does not retain a mutable typed program as proof.

For example, this declaration has valid syntax:

```haxe
@:rustSupportCrate({
  name: "native_page_size_support",
  sourceRoot: "native/native_page_size_support",
  unsafePolicy: "audited",
  targets: ["*"],
  dependencies: []
})
@:native("native_page_size_support::PageSize")
extern class PageSize {}
```

On a host without a reviewed admission helper, the compiler then reports:

```text
[HXRS-SUPPORT-CRATE-SOURCE-ADMISSION-UNAVAILABLE]
```

This result means that the declaration is valid, but the current host cannot
admit its source. On Apple Silicon macOS, the compiler continues through source
admission and publication.

### What Stage 2B does

Haxe 4.3.7 can inspect and read files by pathname. It cannot open one child
relative to an already open parent directory through its macro API.

Another process can replace a pathname component between a kind check and a
later read. The package-owned helper opens each child relative to an open
parent directory. An open directory is called a pinned directory here. A later
pathname replacement cannot redirect reads below that pinned directory.

The helper opens each selected child once, relative to the pinned parent. It
keeps that exact child descriptor for the later directory walk or file read.
It does not reopen the child name after a separate identity check.

This rule avoids an inode-reuse gap. Some filesystems can reuse an inode number
after a replacement. A pathname plus that number is therefore not permanent
authority for a later read. The retained descriptor continues to refer to the
object that the helper opened. The second complete traversal rejects a changed
namespace or changed bytes.

The helper logic is Haxe source compiled through the haxe.rust Metal profile.
A small safe-Rust facade calls the operating-system directory APIs. The facade
contains no `unsafe` block. It does not contain product rules or manifest
policy.

The compiler does not use a shell, `PATH`, a download, or a consumer-side
build. It checks the helper type, link count, size, mode, and SHA-256 digest.

The compiler always copies the bytes read through the validated helper file
descriptor into a private temporary directory. This rule applies to packaged
executable mode and to the `0644` mode that Haxelib 4.1 installs. The compiler
creates the copy exclusively with owner-only executable mode. It syncs and
validates the copy again, executes only that private path, and removes the file
and directory after every result. Replacing the package pathname after its
descriptor was checked cannot change the executed bytes.

The local-host model trusts other processes that run as the same
operating-system user. An owner-only temporary directory does not protect
against a process with that authority. The compiler rejects a helper result if
it cannot remove the private directory after the helper returns.

The helper reads the complete tree twice through pinned directories. Both
passes must return the same paths, file kinds, and bytes. It rejects symbolic
links, hard links, FIFOs, other special files, duplicate classpath matches, and
size-limit violations. It sorts the complete result by UTF-8 path bytes after
the walk, so a file such as `foo.rs` sorts before `foo/bar.rs`. This comparison
detects changes during admission. It does not claim one atomic filesystem
snapshot against a hostile writer.

The helper enforces limits while it discovers and reads the tree. It does not
first collect an unbounded directory or response. Version 1 permits at most 128
real components in one classpath, 32 logical source-path components, 255 UTF-8
bytes in one component, 256 files and 8,448 total entries per crate, 2 MiB per
file, 16 MiB per crate, 32 MiB across all selected crates, and a 40 MiB response.

The helper returns a typed binary response with logical paths and copied file
bytes. Haxe then performs an independent check. It checks the exact manifest,
tree shape, text format, path grammar, file limits, order, and hashes.

The process runner drains stdout and stderr at the same time. It applies fixed
byte limits and a 15-second deadline. The deadline stays active until the child
has exited and both output pipes reach end-of-file. A termination signal is a
failure even when the numeric exit code is zero. Any stderr, partial result,
invalid frame, nonzero exit, signal, timeout, or runner exception discards all
returned bytes and closes the process, pipes, timer, and event loop.

Haxe 4.3.7 declares `eval.luv.Process.kill()`, but its eval runtime omits the
method binding. The runner derives a PID only from its open process watcher.
It keeps that watcher open until the exit callback reaps the child.

The current packaged helper supports Apple Silicon macOS only. The portable
Haxe policy can be reused for another host, but that host must first provide and
prove its own exact packaged binary and native facade. Windows needs a separate
host implementation.

The current proof uses the reviewed Git source package. One command rebuilds the
helper through Haxe/Metal and locked Cargo, then compares the fresh bytes with
the packaged binary:

```text
npm run test:support-crate-admission-package
```

The check also verifies Git mode `100755`, file mode `0755`, the hard-coded
SHA-256 digest, the complete source-input digest, exact Haxe/Rust/Cargo tool
identity, and the locked dependency graph. The source-input identity includes
the real Haxe compiler, its standard library, `.haxerc`, scoped Haxe inputs,
and all checked-in Cargo dependency sources. The package directory contains
`binary-provenance.json`, `dependency-inventory.json`, and
`THIRD_PARTY_NOTICES.md`.

The Haxe launcher receives the repository root as its explicit first scope.
This binds compiler and library selection to the reviewed root `.haxerc` and
`haxe_libraries`. A later compiler `--cwd` changes only the helper's relative
source and output directory. Nested Haxe scope files cannot select unrecorded
compiler or library inputs.

The build selects `aarch64-apple-darwin`, the Rust compiler, the linker, the
macOS SDK, and the deployment target. It clears Haxe path/cache overrides and
Rust flags. It rejects a caller-provided `HAXE_BIN`. Cargo gets a new empty home
directory and reads only the checked-in vendor tree while offline. The evidence
records these inputs. The published dependency graph contains only packages
reachable for Darwin ARM64.

The Haxelib release ZIP includes the helper, its provenance, the dependency
inventory, and the notices. The ZIP records executable mode. The package smoke
test also covers the `0644` mode from Haxelib installation.

The metadata is `metadata-qualified` on Apple Silicon macOS. Stable status requires one released
downstream consumer and a second distinct support-crate shape.

## Stop criteria

Stop and design another facility if implementation requires:

- arbitrary Cargo TOML or a consumer-supplied workspace.
- `build.rs`, procedural macros, or generated `OUT_DIR` source.
- Git, path, or alternate-registry support dependencies.
- support crates that depend on other support crates.
- binaries, examples, benchmarks, integration tests, or arbitrary assets.
- Rust method bodies stored in Haxe strings.
- Rust semantic policy inferred from text matching.
- process-global planning state.
- automatic rewriting of audited support source.
- product-specific fields or compiler recognition.

Use a separately published crate or another reviewed contract when a real need
crosses one of these limits.

## Current evidence

`test/contract/contained_unsafe_boundary_red_state` records the missing
boundary:

- copied unsafe source fails under the generated application's
  `forbid(unsafe_code)` rule.
- an ambient support path compiles but is absent from generated ownership and
  package output.

The focused fixtures prove the declaration grammar, request lifetime, and
immutable publication boundary.

The macOS fixtures prove these boundaries:

- exact and parent-relative classpath admission.
- duplicate classpath rejection.
- nested Rust modules, including `src/platform/mod.rs`.
- symbolic-link, hard-link, extra-file, empty-directory, text, and manifest rejection.
- FIFO rejection without waiting for a writer.
- global UTF-8 path ordering, depth, entry, per-file, per-crate, total-source,
  and response limits.
- byte-exact request and response frames.
- clean exit, stderr, nonzero exit, signal, partial output, inherited-pipe,
  exception-cleanup, and timeout behavior.
- no machine path in the public diagnostic.
- exact generated source and plan hashes after successful source admission.
- exact Cargo and rustc target, version, and executable hashes.
- rejection of a rustc source path outside the private workspace.
- exact local `cfg-if` source, license, version, and feature policy.
- rejection of ungoverned packages and changed `cfg-if` version or feature requests.
- one generated Cargo workspace that passes offline Cargo and strict Clippy checks.
- one typed call from generated application code into an audited support crate.

The publication warm compiler-server fixture uses this sequence:

```text
support -> rejected -> safe -> support
```

The rejected request leaves the accepted output unchanged. The safe request
removes stale support files. The repeated support request produces the same
generated bytes. Invalid field, inline-record-field,
type-parameter (including local generic functions and overloads), local record,
function-argument,
typedef-field, and abstract-field placements remain rejected.

A second warm-server fixture performs admitted requests from two different
caller directories. It also places a fake helper under a caller classpath. All
three requests use the package-owned helper, and the fake helper never runs.
This proves that request working directories and classpaths do not replace the
package helper anchor.

The reconciled independent architecture review and local decision matrix are
in [the original Oracle disposition](oracle-contained-unsafe-support-crate-disposition.md).
The later [source-admission disposition](oracle-support-crate-source-admission-disposition.md)
explains the Stage 2 split and the native helper boundary.
The [publication correction disposition](oracle-support-crate-publication-disposition.md)
records the name-validation and helper-execution corrections found during the
critical Stage 3 review.
The [corrected publication review](oracle-support-crate-publication-correction-disposition.md)
records the remaining dependency-namespace findings and the local host trust
decision before the final correction.
The [final publication review](oracle-support-crate-publication-final-disposition.md)
records why generated dependency keys must be bound explicitly to authored
registry packages before publication can close.
The [execution-closure review](oracle-support-crate-publication-execution-closure-disposition.md)
records the later Cargo target, namespace, source-input, and dependency findings.
