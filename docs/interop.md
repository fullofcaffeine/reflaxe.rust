# Rust Interop (No `__rust__` in apps)

This target supports an escape hatch (`__rust__`) for emitting raw Rust, but the **proposed v1.0
policy is:**

- Application code should stay “pure Haxe” (no raw `__rust__` calls).
- Rust interop belongs in **framework code** (`std/`, `runtime/`) behind typed APIs.

This doc describes the recommended, documented pattern for binding to Rust.

For APIs whose Rust shape needs explicit lifetimes, HRTB, const generics, or macro-heavy setup, use
the [Extern and lifetime-island cookbook](extern-lifetime-island-cookbook.md) as the practical
template.

`@:rustExtraSrc` remains in the generated application crate. It cannot contain unsafe code when the
application forbids unsafe. The
[typed support-crate facility](support-crate-facility.md) uses `@:rustSupportCrate` for a separate,
content-bound crate on supported hosts.

Compiler-generated native wrappers are not a shipped user feature yet. The M94
[native wrapper facility spike](native-wrapper-facility-spike.md) reserves `@:rustNativeWrapper` for
future simple value-wrapper generation, and the compiler rejects that metadata today. Use
`@:rustExtraSrc` plus the native facade manifest for current handwritten helper islands.

## Preferred pattern: `extern` + `@:native(...)` + extra Rust modules

### 1) Write the Rust module (hand-written)

Put a `.rs` file in a directory and include it via `-D rust_extra_src=...`:

- Haxe: `-D rust_extra_src=native` (directory relative to the `haxe` working directory)
- Rust file: `native/my_module.rs`

The compiler copies it into the generated crate and emits `mod my_module;` automatically.

### 2) Bind from Haxe with `extern` + `@:native(...)`

```haxe
@:native("crate::my_module")
extern class MyModule {
  @:native("some_fn")
  public static function someFn(x:Int): Int;
}
```

Notes:

- `@:native("crate::my_module")` maps the extern class to a Rust module path.
- `@:native("some_fn")` maps the Haxe field to the Rust function name.
- Keep the extern surface tiny and then wrap it with more idiomatic Haxe APIs if needed.

### 3) Test it with snapshots or cargo tests

- For small APIs, add a snapshot under `test/snapshot/*` that compiles + builds the generated crate.
- For richer behavior, add `native/*.rs` tests and run `cargo test` in CI (see `examples/tui_todo`).

## Cargo dependencies from Haxe

Prefer declarative dependencies:

- Put `@:rustCargo({ name: "crate_name", version: "x.y" })` metadata on the extern type that needs it.

This keeps Cargo wiring centralized and avoids ad-hoc `Cargo.toml` edits in app repos.

### `@:rustCargo` forms

Two forms are supported:

- Raw TOML line:
  - `@:rustCargo("ratatui = \"0.26\"")`
- Structured object (recommended; deterministic + mergeable):
  - `@:rustCargo({ name: "serde", version: "1", features: ["derive"] })`

The structured form uses the closed v1 grammar below. The compiler rejects extra metadata
arguments, unknown or repeated fields, wrong literal types, empty string values, control
characters, and unsupported source combinations. Diagnostics use stable `HXRS-METADATA-*` or
`HXRS-CARGO-*` identifiers and point to the authored metadata value.

The raw string form remains experimental. It is passed through as a Cargo dependency line and does
not receive the structured form's validation or compatibility promise.

### `@:rustCargo` object fields

Supported fields:

- `name` (required): dependency key; 1 to 64 lowercase ASCII letters, digits, `-`, and `_`; it
  starts with a letter and ends with a letter or digit
- `version`: Cargo version requirement (e.g. `"1"`, `"0.26"`, `"^1.2"`)
- `features`: array of feature strings
- `defaultFeatures`: boolean (`false` to emit `default-features = false`)
- `optional`: boolean
- `path`: local path dependency
- `git`: git URL dependency
- `branch` / `tag` / `rev`: optional git selectors
- `package`: override the package name (Cargo’s `package = "..."` field). It uses the same closed
  name grammar. Because `package` is a Haxe keyword, write it as a quoted object field:
  `"package": "actual-package"`.

The structured object must select at least one dependency location:

- `version` selects a registry version.
- `path` selects a local package.
- `git` selects a Git repository.
- `path` and `git` cannot appear together.
- `version` may appear with either `path` or `git`. Cargo uses the local source during development,
  checks that source against `version`, and uses the registry version when the package is published.
- `branch`, `tag`, and `rev` require `git`, and only one can be present.

`optional` defaults to `false`, and `defaultFeatures` defaults to `true`; those default values are
omitted from generated TOML. An empty `features` array is allowed and emits no `features` key.

If multiple modules declare `@:rustCargo` for the same crate:

- `features` are unioned + de-duped (stable order)
- all other repeated fields must match (conflicts produce a compile-time error)

Compatible pieces may be split across declarations. Validation runs after the complete dependency
has been merged, so one declaration can supply `git` and another can supply its `branch`. The
compiler sorts module declarations and metadata source positions first, which keeps conflict text
and source locations repeatable across builds.

Cargo changes `-` to `_` when a dependency key becomes a Rust crate identifier.
The compiler therefore rejects two generated owners such as `foo-bar` and
`foo_bar`. The root check includes the application package, active compiler
dependencies, structured metadata, and local support crates. It reports
`HXRS-CARGO-CRATE-IDENTITY-CONFLICT` before it changes generated output.

## Extra Rust trait impls (`@:rustImpl`)

Sometimes you want to implement a Rust trait for a **Haxe-emitted type** without dropping down to raw
`__rust__` in app code (for example `Display`, or a small marker trait).

Use `@:rustImpl(...)` metadata on the Haxe class/enum:

```haxe
@:rustImpl("std::marker::Unpin")
@:rustImpl("std::fmt::Display",
  "fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {\n" +
  "  write!(f, \"Foo({})\", self.x)\n" +
  "}")
class Foo {
  public var x:Int;
  public function new(x:Int) this.x = x;
}
```

Supported forms:

- `@:rustImpl("path::Trait")` emits an empty impl block: `impl path::Trait for Type { }`
- `@:rustImpl("path::Trait", "fn ...")` emits the provided string as the **inner body** of the impl block
- `@:rustImpl({ trait: "path::Trait", body: "fn ...", forType: "SomeType" })` (advanced)
  - `forType` overrides the Rust type name used on the right-hand side of `for ...`

The strings that identify the trait and optional target type are parsed at the metadata boundary.
After that, the compiler keeps the impl header as typed Rust structure, so analysis can see its paths
and generic arguments. When a body string is supplied, only that inner body remains raw metadata;
the surrounding `impl Trait for Type { ... }` syntax is still compiler-owned and structurally printed.
The positional form is intentionally strict: use exactly one string for a marker impl or exactly two
strings for an impl with a body. Extra arguments and non-string bodies are reported at compile time
instead of being ignored or silently reinterpreted as marker impls.

Limitations:

- Rust orphan rules still apply. In practice, this is primarily useful for implementing external traits
  for **local types** (types emitted by this compiler). If both the trait and the target type are
  external, Rust will reject the impl.
- Trait paths use the compiler's closed structural metadata grammar. It accepts stable path forms used
  by current fixtures, including trailing commas in generic/function-trait argument lists and signed
  decimal const arguments such as `Marker<-1,>`. Braced const expressions such as `Marker<{ N + 1 }>`
  are not modeled yet; use a named const path or a typed extern/native island instead of hiding that
  expression in compiler-owned syntax.
- Impl body strings are a narrow metadata escape hatch, not the long-term app authoring model for
  common Rust trait patterns. See [Metal trait, impl, and bound model](metal-trait-impl-bound-model.md)
  for the current contract and planned typed surfaces. The compiler-wide
  [raw-authority inventory](rust-raw-authority.md) proves that the body is the only metadata-owned
  raw producer and that no compiler-owned raw lowering remains.

## Escape hatch: `__rust__` injection (framework-only)

If a binding is awkward to express as an extern (generics/closures, tricky lifetimes, etc.), you can
use `__rust__` **inside framework code** as a last resort.

Two ways exist:

- `untyped __rust__("...{0}...", arg0)` — works in normal (non-macro) modules
- `reflaxe.rust.macros.RustInjection.__rust__("...{0}...", arg0, arg1, ...)` — macro shim that provides a
  typed callable surface (and helps in files that also define macros)

Important:

- Examples/snapshots are guarded by `-D reflaxe_rust_strict_examples` and will fail if `__rust__`
  leaks into user code via inlining.
- Both injection branches are listed explicitly in the generated
  [raw-authority inventory](rust-raw-authority-inventory.json); adding another producer requires a
  reviewed inventory update.

## Scoped raw authority (`@:rustAllowRaw`)

If a narrow low-level abstraction module genuinely needs raw `__rust__`, you can mark the owning
type/module with `@:rustAllowRaw`.

Use this sparingly:

- good fit: a small user-owned bridge module that cannot be expressed cleanly as an extern yet
- bad fit: application business logic, examples, or general "Rust everywhere" authoring

Important limits:

- `@:rustAllowRaw` only relaxes strict boundary enforcement (`reflaxe_rust_strict` and
  `reflaxe_rust_strict_examples`) for the tagged module.
- It does **not** bypass `metal` or `@:rustMetal` raw-fallback restrictions.
- If the same module is compiled as `metal` or tagged `@:rustMetal`, raw fallback still errors.

Practical rule:

1. Prefer typed externs and metadata first.
2. If that still cannot express the boundary, use `@:rustAllowRaw` in one small wrapper module.
3. Keep the rest of the codebase on typed Haxe APIs.

## Dynamic boundaries (stdlib compatibility)

Some Haxe std APIs are intentionally dynamic across all targets. For those, this backend keeps
`Dynamic` only at the API boundary, then converts immediately to typed data.

Current important example:

- `haxe.Json.parse(text):Dynamic`
  - Required by upstream std API contract.
  - Rust runtime parses with typed `serde_json::Value`.
  - The `Dynamic` value is only the outward compatibility layer.
  - `var item:Item = haxe.Json.parse(text)` works as in other Haxe targets, for records, nested records,
    and arrays. As in Haxe, nothing checks the text when it gets the type. A field with another kind of
    value throws a catchable error when it is read, and a missing reference field is `null`.
  - Rust arrays have one element type, so an array from JSON must become a typed array. Inside a parsed
    record this happens once, in place, and all users of the record then share the typed array.
  - Three uses that Haxe allows throw a catchable error instead: reading one array field with two element
    types (`Array<Int>` and later `Array<Float>`), reading a field with a type when other code still holds
    its untyped array, and storing a value of another type through the untyped record afterwards.
  - An untyped array that gets a type directly (`var names:Array<String> = data`) becomes a new array, so a
    later `push` through the untyped value is not seen in `names`.
    The same holds the other way: `var items:Array<Dynamic> = data` (or `var items = data.list; items[0]`, which
    Haxe types so) is the array itself only when it was made as an untyped array. Any other array is copied, such as an `Array<Int>` or an `Array<Array<Dynamic>>`: its rows stay shared, but a row added to the copy is not in the original.
  - `haxe.Json.parseValue(text):haxe.json.Value` is the checked path. Prefer it for input that you do not
    control, and in compiler/runtime/example code.

Rule of thumb:

- If upstream API requires `Dynamic`, keep it only at that seam and document the conversion path.
- Otherwise, prefer typed externs/typedefs/classes end-to-end.
