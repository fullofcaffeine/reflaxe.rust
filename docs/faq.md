# FAQ

This FAQ is for two audiences at once:

- Rust-native readers asking what kind of Rust `reflaxe.rust` emits and how much runtime machinery
  is involved.
- Haxe-native readers asking which Haxe semantics carry over when Rust is the target.

For the full contract model, read [Profiles](profiles.md). For adoption posture, read
[Production Readiness](production-readiness.md).

<!-- BEGIN GENERATED ARCHITECTURE CAPABILITY SUMMARY -->
Architecture-claim status: **3 closed**, **7 qualified**, **1 open**.
The implemented architecture disproves the old claim that a usable Haxe-to-Rust backend is impossible without either a tracing GC or lifetime annotations everywhere, but the evidence still supports bounded, qualified claims rather than universal parity.
Review the exact evidence, exclusions, and blocking Beads in the [generated architecture capability claims](architecture-capability.md); this summary does not authorize stable 1.0 or an unqualified “all Haxe to handwritten-quality Rust” claim.
<!-- END GENERATED ARCHITECTURE CAPABILITY SUMMARY -->

## How much of the portable API has executable proof?

The current report inventories `603` operations from portable candidate and admitted types.
Executable tests prove `73` operations. `528` operations still lack one or more required proof
classes, and `2` operations remain explicit exclusions.

Compile coverage is broader than runtime proof. An operation can compile and still lack a focused
test for errors, lifecycle behavior, platform differences, or exact Haxe semantics. The
[semantic confidence summary](semantic-confidence-summary.md) lists the current counts, proof
commands, qualifications, and remaining gaps.

## Is there garbage collection support?

There is no always-on tracing garbage collector in the normal generated Rust output.

`reflaxe.rust` preserves Haxe reference semantics with Rust-owned values and a small runtime crate
(`hxrt`) where Haxe semantics require one. Today, ordinary Haxe reference values are represented
with runtime handles such as `HxRef<T>`, which use Rust shared ownership and interior mutability
rather than a tracing GC.

That means:

- Rust still drops owned values when their owners go away.
- Shared Haxe-style references are reference-counted by Rust primitives.
- Strong reference cycles are not automatically collected like they would be by a tracing GC. If
  your application builds long-lived cyclic object graphs, design an explicit break/cleanup point or
  use a more Rust-shaped data model.
- `hxrt` is not a VM-level garbage collector. It is a Rust runtime support crate for Haxe semantics
  such as reference values, arrays, nullable strings, dynamic values, exceptions, selected std/sys
  APIs, and async/threading glue where enabled.

From the Haxe side, you usually do not manually free memory. From the Rust side, the model should be
read as Rust ownership plus explicit runtime handles where portable Haxe behavior needs them.
The exact protected behavior, payload qualifications, and deterministic lifecycle evidence are in
[HxRef Lifecycle and Payload Contract](hxref-lifecycle.md).

## How does memory management work?

The short version:

- Pure value-like data should lower to ordinary Rust-owned values where the active contract permits
  it.
- Haxe class instances and other Haxe reference values use runtime reference handles so assignment,
  aliasing, nullability, mutation, and thread crossing can follow Haxe expectations.
- Uninitialized Haxe class fields keep Haxe's nullable-reference default: generated Rust stores a
  null `HxRef<T>` handle instead of eagerly calling nested class constructors.
- `portable` keeps Haxe semantics first, even when that needs `hxrt`.
- `metal` is the opt-in Rust-first contract for native handles, scoped borrows, RAII-style guards,
  stricter boundaries, and reduced/no-runtime experiments.

Concrete examples:

- `Int`, `Bool`, `Float`, and many enum/value paths lower toward normal Rust scalar/value shapes.
- Admitted `reflaxe.std.Option<T>` and `reflaxe.std.Result<T, E>` surfaces lower to Rust
  `Option<T>` and `Result<T, E>` on this backend when those modules are supplied by the shared
  package or an explicit local dependency. This haxelib does not currently ship the canonical
  `reflaxe.std` module definitions.
- `Array<T>` currently maps to a lightweight runtime array over a shared `Vec<T>` handle because
  Haxe arrays are nullable, assignable reference values with mutation semantics.
- Portable nullable strings use the runtime string representation. Metal defaults to non-null Rust
  `String` semantics unless you ask for nullable strings.

The design goal is not "wrap everything because it came from Haxe." The goal is to use native Rust
representations whenever Haxe-observable behavior permits it, and to keep any remaining runtime cost
visible, measured, and justified.

## Is the generated Rust meant to look like hand-written Rust?

Yes. Generated Rust quality is a product requirement, not a cosmetic nicety.

The target should emit readable, `rustfmt`-friendly, warning-clean Rust with native representations,
predictable ownership, and minimal avoidable cloning/allocation. When good Haxe source still emits
poor Rust, that is treated as a generic compiler/runtime improvement opportunity rather than a reason
to write awkward Haxe or hide Codex/app-specific hacks in the backend.

Generic helper signatures are part of that output-quality contract. When a helper returns or accepts
a generated class payload such as `Payload<T>`, the compiler should propagate the payload's Rust
trait bounds into the helper signature at compile time instead of adding an `hxrt` workaround.

Generic abstract calls also keep the concrete owner types that Haxe selected. A callback on
`Window<Int>` therefore uses `Fn(i32) -> i32`, with no unresolved Rust `T` at the call.

A final Haxe `return value` in a non-`Void` function becomes the Rust block's tail value. Early
returns and `return;` still use explicit Rust return statements because they control when the
function stops.

Generic instance methods follow the same rule across inheritance. The compiler keeps each method's
type parameters and inferred bounds on concrete class methods and generated trait implementations.
The generated Rust currently requires a concrete class value for a generic method. Other methods on
the same trait remain available through polymorphic base-class values.

The project tracks this with snapshot tests, generated output review, `rustfmt`, warning controls,
performance/HXRT overhead benchmarks, profile contract reports, and a metal idiom count guard that
tracks selected clone/borrow/runtime-reference counters for curated output-shape fixtures.

## Why does my generated crate leave out standard-library code I did not use?

Haxe's dead-code elimination (`-dce std`, the default) now applies to the framework's own
standard library the same way it applies to Haxe's std: unused classes, enums, and methods are not
emitted. A one-line program used to generate about 6,000 lines of Rust (every map type, `Int64`, the
standard streams, and more); it now generates only the modules it reaches. Across the snapshot suite
this removed about 1.1 million generated lines without changing any program's output, and it makes
both the Haxe step and the Cargo build faster.

Your own code keeps Haxe's normal rules: under `-dce std` it is not pruned, and under `-dce full` it
is. If something is only reached by name at runtime, for example `Type.resolveClass("my.Type")`, mark
it `@:keep` (or reference it from typed code) as you would on any Haxe target.

## Do Haxe-authored Rust tests need a link call from the application?

No. `cargo hx test` discovers `public static` methods marked with `@:rustTest` below the main class
source root. Normal application code does not need to reference the test class. The compiler uses
source text only to find candidate modules. Haxe's active conditional branches and typed metadata
decide which methods become native Rust test wrappers. Comments, strings, and inactive target
branches that contain `@:rustTest` do not load a dormant module. Ordinary builds do not retain these
unreferenced test modules.

See [Haxe-authored Rust tests](haxe-rust-tests.md) for the accepted signatures, metadata forms, and
generated wrapper behavior.

## Can a Rust compiler error point back to my Haxe code?

The compiler now emits `rust-source-map.json` with every generated crate. It records exact,
content-hashed Rust byte ranges and maps them either to a Haxe source position or to an explicit
compiler-generated reason. Lookup requires the complete generated filename and matching file bytes;
it does not guess from a basename or stale line number.

This is the mapping foundation, not yet a claim that every Cargo/rustc error is automatically
rewritten into a polished Haxe diagnostic. Also, running rustfmt changes the generated bytes and
intentionally invalidates the old map. See [Rust-to-Haxe source maps](rust-source-maps.md) for the
schema, exact-lookup rules, and current integration boundary.

## What are `portable` and `metal`?

`portable` is the default Haxe-semantics-first contract. Use it for normal application code,
migration paths, and code that should stay Haxe-shaped.

`metal` is the Rust-semantics-first contract. Use it for hot paths, Rust-native APIs, typed native
boundaries, explicit ownership/borrow-shaped code, and reduced/no-runtime work.

The long-term metal direction is haxified Rust: Rust-native authority expressed with Haxe
constructs, typed metadata/macros, constrained DSLs, and small extern facades where Rust's lifetime
or type-system surface is too rich to encode directly. See
[Metal haxified Rust roadmap](metal-haxified-rust-roadmap.md).

`idiomatic` is not a profile selector. It is the output-quality bar for both contracts:

- idiomatic portable output when Haxe semantics are preserved;
- idiomatic metal output when Rust-first semantics are intentionally selected.

Read [Portable near-native guidance](portable-near-native-guidance.md) when deciding whether a hot
path can stay portable or should move to metal.

## Should I start with `portable` or `metal`?

Start with `portable` unless you already know the source contract must be Rust-first.

Move a module or boundary to `metal` when you have a concrete reason:

- the source should use Rust-native APIs;
- a native handle, borrow, or RAII guard is the real model;
- an app boundary should reject dynamic/reflection-heavy behavior;
- a measured hotspot still needs a Rust-first contract after portable lowering is already clean.

Do not choose `metal` as a vague "make it fast" switch. The backend should make portable output fast
when it can prove Haxe semantics are preserved.

## How much runtime overhead should I expect?

It depends on the semantics your program uses.

Code that stays in scalar/value-like, typed, non-dynamic paths can get close to ordinary Rust
lowering. Code that uses Haxe reference semantics, nullable strings, `Dynamic`, reflection-like
operations, exceptions, arrays, threads, async helpers, or std/sys APIs may use `hxrt`.

The compiler should still answer compile-time questions at compile time. Optional field metadata,
literal defaults, static access paths, and other typed-AST facts should be lowered into generated Rust
rather than moved behind runtime helper APIs.

That includes the narrow typed reflection subset. For example, `Reflect.compare` over typed `Int`,
`Float`, and `String` lowers to direct Rust comparison code instead of an `hxrt` helper.

The project treats runtime overhead as a measured budget. See
[HXRT overhead benchmarks](perf-hxrt-overhead.md) for the current benchmark protocol and
[Portable near-native guidance](portable-near-native-guidance.md) for the optimization posture.
Hot-loop ratios recorded before 2026-11-30 are not valid evidence, because optimization removed the
handwritten workload; the committed baseline now uses the repaired workload. See the
[current evidence limit](perf-hxrt-overhead.md#current-evidence-limit) before interpreting those results.
When a runtime/tool-shaped consumer pressure appears, it should be reduced to one of the generic
fixtures in the [Consumer runtime benchmark corpus](consumer-runtime-benchmark-corpus.md) before it
becomes a compiler or runtime gate.

## Can I build without `hxrt`?

Sometimes, in `metal`.

`-D rust_no_hxrt` is a metal-only minimal-runtime mode. It omits the bundled `hxrt` dependency and
fails if generated output still needs runtime support. This is useful for constrained Rust-first
islands, but it is not the default Haxe compatibility path.

See [Defines Reference](defines-reference.md#contracts-and-semantics).

## Should application code import `hxrt.*` directly?

No. `hxrt` is the compiler's typed semantic-runtime implementation, not an application API. Use the
ordinary Haxe/std surface for portable semantics or a documented `rust.*` facade for Rust-native
ownership and metal behavior. Those public APIs may use `hxrt` internally without exposing its
handle/module layout as a compatibility promise.

The same rule applies to compiler implementation modules under `reflaxe.rust.*`, boundary aliases
under `haxe.BoundaryTypes.*`, and helpers under `rust._internal.*`. A direct import or fully qualified
reference fails with `HXRS-INTERNAL-HELPER-IMPORT`. The explicitly documented
`reflaxe.rust.macros.RustInjection` shim is the sole current exception and remains experimental raw
authority; normal application code should prefer typed facades and `rust.metal.Code`'s scoped rules.

## Are `std/rust/native/*.rs` helpers a second runtime?

No. They are allowed only as narrow typed helper islands behind documented Haxe facades.

Some helpers are `no-hxrt` native facades for Rust-first metal surfaces, such as file/process/TCP/UDP
helpers. Others are explicit `hxrt-bridge` helpers for existing Haxe runtime representations such as
arrays, strings, iterators, or map storage. That distinction is now machine-checked in
[`docs/native-facade-manifest.json`](native-facade-manifest.json).

The rule of thumb is: prefer compiler lowering for pure typed-AST/literal/metadata transformations;
use a native helper only for real Rust resource/lifecycle/native-shape boundaries; reject helpers
that introduce dynamic handles, broad registries, portable semantics under `rust.*`, or undeclared
runtime dependencies.

See [Native facade helper policy](native-facade-policy.md).

## Can typed Haxe metadata add a contained Rust support crate?

The compiler can admit and publish a validated source bundle on Apple Silicon macOS. It rejects links, special files, changed trees, and limit violations.

Successful admission adds the crate below `support-crates/`. The compiler connects it with a relative path dependency in one Cargo workspace.

Before publication, the compiler checks a private workspace with an exact Cargo and rustc pair. The
workspace has an empty Cargo home and uses offline mode. Rustc must report only source files that the
compiler copied into that workspace.

Support metadata requires `-D rust_no_build` or `-D rust_codegen_only`. The compiler does not start
its normal ambient Cargo command after publication. Run Cargo on the generated workspace as an
explicit later action.

Support dependencies require package-owned source bytes. The current policy admits only `cfg-if`
version `=1.0.4`, with default features disabled and no selected features. Other support dependencies
stop with `[HXRS-SUPPORT-CRATE-EXECUTION-CLOSURE]` before generated output changes.

The application keeps `#![forbid(unsafe_code)]`. The support crate gets its selected `forbid` or `audited` unsafe-code policy.

Generated Cargo names use a closed grammar. Each generated dependency table has
one normalized identity map. The root map also includes active compiler-owned
`hxrt` and the implicit Rust roots `std`, `core`, `alloc`, and `test`. The
compiler rejects those roots, Rust keywords, and collisions such as `foo-bar`
with `foo_bar` before it starts native source admission or changes accepted
output. This prevents dependency metadata from redirecting generated paths
such as `std::net` to another package.

Generated registry entries use that normalized identity as their dependency
key and include the authored Cargo package in an explicit `package` selector.
An upstream package's own Rust library name therefore cannot silently replace
the identity that the compiler checked.

Linux, Windows, and Intel macOS stop before source admission. See [Typed Rust support-crate facility](support-crate-facility.md) for the limits and evidence.

## Does the Haxe stdlib lower to efficient Rust?

That is the goal wherever semantics allow it.

The target should prefer direct, idiomatic Rust lowering for stdlib operations when a native Rust
primitive has the same behavior. When Haxe semantics require runtime help, the runtime layer should
be as thin and optimized as practical. If an stdlib path pays unnecessary wrapper/runtime tax, that
should become a backend/runtime optimization issue, not a permanent source-level workaround.

For example, `String.substring(start, end)` is lowered by the compiler to Haxe-compatible
clamp/swap bounds logic plus the existing string slicing helper; it should not generate a phantom
Rust `substring` method call.

Current support and proof depth are tracked in the [Feature support matrix](feature-support-matrix.md)
and [Stdlib Parity Policy](stdlib-policy.md).

## Can Haxe code use low-level Rust primitives?

Yes, intentionally.

The `rust.*` API surface exposes Rust-shaped concepts such as references, mutable references,
borrows, vectors, maps, slices, `Option`, `Result`, paths, and selected native/system concepts.
These are best used at typed native boundaries, in `metal`, or in clearly marked Rust-first modules.

Use `rust.Vec.of([first, second])` when all native vector values are present at one call site. The
Metal backend emits `vec![first, second]` directly. The source array literal does not create a Haxe
`Array` value or require `hxrt`. Use `VecTools.fromArray` to convert a stored Haxe `Array` explicitly.

For Haxe `Array<T>` values in metal code, `SliceTools.with(...)` and `MutSliceTools.with(...)` borrow
the underlying storage as scoped Rust slice views instead of cloning the array into a temporary
`Vec<T>`.

For systems APIs, keep the contract split in mind. Portable `sys.io.File` and `sys.io.Process`
preserve Haxe semantics and may use `hxrt` for handles, streams, exceptions, and platform behavior.
Rust-native metal code should use typed `rust.*` facades instead. Today that includes the first
`rust.fs.NativeFiles` file/path slice and the `rust.process.NativeCommands` owned-command slice.
`rust.process.CommandOutput` covers status/stdout/stderr from one owned run, and the process facade
now supports explicit command working directories, typed environment set/remove/clear operations, and
combined cwd+env plus one-shot stdin-input and stdin+cwd+env owned-command calls. Use
`rust.process.CommandSpec` when a command needs one typed owned config value for program/args plus
optional cwd, env, and stdin settings. Use the `Detailed` command/output methods with
`rust.process.CommandError` when recovery needs typed IO/stdin/UTF-8 error categories instead of
String-only diagnostics. Use `rust.process.CommandChild` only for the narrow no-hxrt lifecycle
case: spawn from a `CommandSpec`, write and close one stdin payload, wait, or kill and wait.
Use `rust.process.CurrentProcess` for bounded binary stdin/stdout and one UTF-8 stderr diagnostic in
a small protocol helper. It validates byte values, flushes writes, and returns closed typed errors.
These facades are not a live `sys.io.Process` stream, shell, or async replacement.
For networking, `rust.net.NativeTcp` is a narrow blocking localhost TCP proof with typed
`TcpListener` / `TcpStream` wrappers, and `rust.net.NativeUdp` is a narrow blocking localhost
datagram proof with a typed `UdpSocket` wrapper. The TCP facade supports UTF-8 streams and
byte streams as `rust.Vec<Int>` values; the UDP facade supports UTF-8 datagrams and byte datagrams
with the same typed byte representation. Send bytes are validated before converting to Rust `u8`.
`rust.net.SocketAddr` carries typed loopback addresses returned by `localAddr()` into later
bind/connect/send calls, including OS-assigned port `0` flows, without string parsing or raw Rust.
Use socket `Detailed` methods with `rust.net.SocketError` when recovery needs typed invalid-input,
IO, or UTF-8 categories instead of String-only diagnostics. These are not portable
`sys.net.Socket` parity, TLS, async networking, live stream adapters, DNS, external networking, or
arbitrary host/address APIs yet.

Prefer typed APIs and helpers over raw Rust injection. Raw `untyped __rust__(...)` remains an escape
hatch for narrow low-level abstraction modules, but app code should normally use typed externs,
metadata, or framework facades.

See [Interop](interop.md), [Metal profile](metal-profile.md), and
[Lifetime encoding design](lifetime-encoding.md). For the broader compiler/API direction, see
[Metal haxified Rust roadmap](metal-haxified-rust-roadmap.md). For the current file/process/socket
handle plan, see [Metal systems facades roadmap](metal-systems-facades-roadmap.md).

## Can Haxe express Rust lifetimes?

Partially, through scoped borrow helpers rather than Rust lifetime syntax.

Haxe does not have native lifetime parameters, so `reflaxe.rust` models the useful first slice as
lexical borrow regions: `Borrow.withRef/withMut`, `SliceTools.with`, `MutSliceTools.with`, and
`StrTools.with`. The callback token is a borrow-only value and must not be returned, stored, assigned
outside the region, captured by a returned closure, or escaped through a local alias. Owned values
derived from the borrow are fine. Overlapping local-source mutable scopes such as nested
`Borrow.withMut(values, ...)` or `MutSliceTools.with(values, ...)` are rejected before Rust codegen;
sequential scoped mutable borrows of the same value are accepted.

Thread/task spawn boundaries also reject captured borrow-only values such as `rust.Ref<T>`,
`rust.MutRef<T>`, `rust.Slice<T>`, `rust.MutSlice<T>`, and `rust.Str` under the Send/Sync policy.
Wrapper/constructor/helper/object escapes and `throw` payloads are rejected when the escaped value
still contains a borrow-only type; more complex source-provenance checks remain compiler follow-up
work.

See [Lifetime encoding design](lifetime-encoding.md).

## How should I model Rust RAII guards?

Use scoped callbacks for simple lexical guards, and extern Rust islands for lifetime-heavy APIs.

`rust.concurrent.Mutexes.withRef/withMut` and `rust.concurrent.RwLocks.withRead/withWrite` keep the
real Rust guard inside HXRT and pass a scoped `rust.Ref<T>` / `rust.MutRef<T>` token to the callback.
Returning or storing that token is rejected by the borrow-region analyzer. File, socket, TLS,
transaction, parser, or `unsafe` guard APIs should usually use a small typed extern facade that
returns owned values.

Do not access that same mutex/RwLock handle from inside its callback. The guard stays held to preserve
atomicity, and HXRT turns same-handle reads, writes, updates, nested callbacks, and RwLock upgrades into
a catchable `HXRT-LOCK-REENTRANCY` String instead of a deadlock. Accessing another handle is allowed,
but multi-threaded code must still follow a consistent global lock order.

See [RAII guard and lifetime-island rules](raii-guard-lifetime-islands.md).

## Can I use Rust crates from Haxe?

Yes. The preferred path is typed interop:

1. Define a typed Haxe extern/facade.
2. Add Cargo dependencies with metadata or generated project configuration.
3. Keep crate-specific details behind a small boundary module.
4. Use raw Rust only inside the boundary if the typed facilities cannot express the operation yet.

This keeps Haxe application code reviewable and keeps generated Rust close to normal Rust module
ownership.

For lifetime-heavy, HRTB, const-generic, macro-heavy, or `unsafe` Rust APIs, use the
[Extern and lifetime-island cookbook](extern-lifetime-island-cookbook.md) pattern: put the Rust-only
complexity in a tiny Rust module and expose a typed Haxe facade.

## Should I commit the generated `Cargo.lock`?

Yes, for an application. The lockfile belongs to the generated app, the compiler preserves it across
regeneration, and CI/release builds should pass `-D rust_cargo_locked` so Cargo fails if the manifest
and reviewed lock disagree.

Generated manifests use Cargo resolver 3 and declare Rust `1.96.0`. That makes first resolution
prefer semver-compatible dependency versions whose published Rust requirements fit the floor, but it
cannot protect crates that omit `rust-version` or a graph with no compatible release. Resolve
intentional dependency updates on the supported minimum Rust, review and test the lock diff, then
commit it. The locks in the compiler's compatibility baseline are evidence for its representative
test graphs and must not be copied into an application.

See [Rust Toolchain Policy](rust-toolchain-policy.md) for the exact resolution and refresh contract.

## Does Haxe `Dynamic` work?

Portable supports intentional dynamic boundaries, but `Dynamic` is not free and should not be used as
a default data model for Rust-facing code.

From a Rust-native perspective, dynamic values usually imply runtime boxing, downcasts, field lookup
helpers, and weaker static guarantees. From a Haxe perspective, use `Dynamic` at real dynamic
boundaries, then decode into typed structures as soon as practical.

`metal` is deliberately stricter around reflection/runtime-introspection and dynamic map semantics.

See [Dynamic boundaries](dynamic-boundaries.md).

## Do anonymous records work?

Portable supports typed anonymous structural records by lowering general record literals to a small
runtime object (`HxRef<hxrt::anon::Anon>`). Required fields are accessed through their declared Haxe
types, including `Int` fields returned from helpers or decoded from `haxe.json.Value` helpers.

Omitted `@:optional` fields also work: generated Rust checks whether the runtime anonymous object has
the key and returns the field type's Haxe null representation when it is absent.

Anonymous fields declared with a scoped Rust borrow—`rust.Ref<T>`, `rust.MutRef<T>`, `rust.Slice<T>`,
`rust.MutSlice<T>`, or `rust.Str`, including nullable forms—are rejected because those references are
valid only inside their callback, while a runtime anonymous record owns its fields. The same rule
applies when a normal Haxe abstract wraps the borrowed field or the complete record: the abstract
disappears in generated Rust, so it cannot make the reference live longer. The compiler follows
applied typedef parameters, `Null`, and ordinary non-core abstracts, then checks every declared
field—including an `@:optional` field omitted from the literal—before the record is created or
converted to `Dynamic`. It also checks scoped borrows retained inside array elements, function
arguments/results, and class or enum type parameters, because those types remain present in generated
Rust. Cycle detection uses real typed declaration identity and applied arguments rather than display
text, so bound monomorphs and lazy wrappers cannot look like false cycles. It does not blindly open
unrelated `@:coreType` abstracts, whose backing representation is compiler-defined.

This complete check prevents runtime-name reflection and writes through a `Dynamic` alias from
bypassing the rule after the field declaration is no longer visible. A direct write points to the
exact stored value; an omitted field points to the anonymous value whose complete shape is
unsupported. Store an owned `T` value instead. Supporting a borrowed field would require a new
guarded-read API that ties the returned reference to the record's read lock; the current
value-returning field API cannot promise that lifetime safely.

Field names do not silently change the representation. A mutable anonymous record with function-valued
`hasNext` and `next` fields remains a shared record even though Haxe also accepts it as an iterator. It
can be aliased, have a function field replaced through either alias, retain reference equality, and be
used in `for` loops. Function-valued reads release the record borrow before invoking user code, so the
callback may mutate the same record without deadlocking generated Rust.

The compiler also handles the separate nominal forms produced when Haxe inlines `Array.iterator()` and
`Array.keyValueIterator()`. `haxe.iterators.ArrayIterator<T>` and `ArrayKeyValueIterator<T>` are adapted
directly to the existing typed Rust iterator value rather than referenced as upstream std modules that
are not shipped in the generated crate. Key/value iteration produces the ordinary shared anonymous
`{key, value}` item representation with ordered integer indices. The array expression is evaluated once,
and passing or returning either iterator through typed helpers preserves a shared cursor when the caller
reuses the binding.

`haxe.DynamicAccess<T>` has a different iterator contract and is not eagerly converted to an array.
Its iterator captures the available keys at construction, then reads each value from the live dynamic
object when `next()` runs. Passing or returning the nominal value through `Iterator<T>` or
`KeyValueIterator<String,T>` uses a callback-backed structural bridge over the same cursor, so mutations
made after construction remain visible. The key order is still unspecified, matching Haxe.

The Unicode string iterator classes are also shipped as nominal Rust-target modules. They yield Unicode
scalar code points, and the key/value form reports zero-based logical character positions—not Rust UTF-8
byte offsets. Passing them through `Iterator<Int>` or `KeyValueIterator<Int,Int>` helpers keeps one shared
cursor and evaluates each source expression once.

## How does `null` work?

Haxe nullability is preserved where the active contract says it must be.

In portable, strings default to a nullable runtime representation so Haxe string null behavior is
available. In metal, `String` defaults to non-null Rust `String` semantics; use `Null<String>` when a
nullable value is the real contract.

For Rust-native optional values, prefer typed option shapes. Use `rust.Option<T>` for explicit
Rust-native code; use `reflaxe.std.Option<T>` only when the shared portable package is available
and the source should stay cross-backend.

Reference-like Haxe values such as classes already have explicit runtime null handles. Generic APIs
like `Array<Class>.shift()` may use `Option` internally, but typed `Null<Class>` callsites map the
empty case back to that null handle.

See [Null option](null-option.md).

## Why are my small classes slow, and how do I get a plain Rust struct?

Every Haxe class is a reference, so the compiler stores each instance behind a shared, locked
handle (`HxRef<T>`). Small value types such as vectors or colors pay for an allocation, and each
field read takes a lock. Inside a method, number or `Bool` field reads of `this` in one expression
with no call between them share one lock.

Mark the class `@:rustStruct`, declare it `final class`, and make every field `final` with type
`Int`, `Float`, `Bool`, or another struct. The compiler then emits a plain
`#[derive(Clone, Copy, Debug)]` Rust struct with `self` methods, stored inline in arrays and in
other classes. Program output stays the same as on other Haxe targets: the compiler rejects the few
operations that would show the difference between a copy and a reference, such as `==`, `null`,
and `Dynamic`, at the exact line. The one opt-in exception is metal with
`@:rustDerive("PartialEq")`, where `==` compares field values (Rust semantics), so two equal-valued
structs compare equal where Haxe would compare identity.

Often you do not need the metadata: the compiler emits the same struct for an ordinary class with only
`final` fields of those types when no code compares its values, stores them as `null` or `Dynamic`, or
looks them up by reflection. Build with `-D rust_value_struct_inference_report` to see which classes
were converted and why the others were not.

See [Value structs](value-structs.md#inferred-value-structs).

## Does async/concurrency work?

There is a typed, codegen-backed Rust-first async preview, but it is experimental and excluded from
the proposed `1.x` compatibility promise. It is not a blanket promise that every Haxe async or
threading pattern maps to every runtime mode.

Pinned `0.x` applications can use the documented shapes, but must add app-specific tests around task
panic/throw propagation, cancellation, joining/drop, resource release, thread crossing, IO,
shutdown, nested runtimes, and process-global adapter selection. For Rust-native readers, the
current model is an explicit preview runtime adapter rather than hidden async magic.

For direct `sys.thread` use, terminated children no longer retain an addressable queue: a later send
throws `HXRT-THREAD-NOT-ALIVE`. Uncaught Haxe callbacks terminate only that child and report
`HXRT-THREAD-UNCAUGHT`. EventLoop repeats survive a caught callback throw unless explicitly
cancelled, and `runPromised` without a matching `promise` throws
`HXRT-EVENTLOOP-PROMISE-UNDERFLOW` before queueing the callback.

See [Async contract](async-contract.md), [Async/Await guide](async-await.md), and
[Concurrency posture](concurrency-posture.md).

## Is this production ready?

Use it for controlled production only on paths that your application tests. Add smoke tests for each
runtime, operating-system, and external-service boundary that your application uses.

Do not read "production-ready" as proof for every Haxe, standard-library, or system operation on
every host. The support matrix, semantic confidence report, and your application tests define the
real production surface.

Core portable `Sys` and standard-stream failures now enter Haxe `try/catch`. Invalid cwd and direct
spawn errors are catchable. Broken stdout produces a typed `haxe.io.Error`, and stdin errors are not
reported as EOF. `Sys.cpuTime` remains experimental. It throws instead of returning the incorrect
wall-clock placeholder from older releases.

`Sys.putEnv` is also experimental for stable admission. Use it during single-threaded startup.
Windows permits concurrent process-environment mutation. On non-Windows hosts, Rust cannot guarantee
safe mutation after threads or foreign environment readers exist. Use child-process-specific
environment configuration in concurrent production programs.

See [Production Readiness](production-readiness.md), [Feature support matrix](feature-support-matrix.md),
and [Semantic confidence summary](semantic-confidence-summary.md).

## Can I edit the generated Rust?

No. Treat generated Rust as build output.

If the generated Rust is wrong, inefficient, unreadable, or missing a capability, fix the Haxe source,
the compiler, or the runtime. Manual edits to generated Rust will be overwritten and hide the actual
backend issue.

## What should a first user read next?

- Haxe-first path: [Start Here](start-here.md), [Profiles](profiles.md), and
  [Examples matrix](examples-matrix.md).
- Rust-first path: [Metal profile](metal-profile.md), [Portable vs metal authoring](portable-vs-metal-authoring.md),
  and [Interop](interop.md).
- Production evaluation: [Production Readiness](production-readiness.md), [Feature support matrix](feature-support-matrix.md),
  [HXRT overhead benchmarks](perf-hxrt-overhead.md), and
  [Consumer runtime benchmark corpus](consumer-runtime-benchmark-corpus.md).
