# Metal Contract (`-D reflaxe_rust_profile=metal`)

`metal` is the Rust-first contract for performance-sensitive code paths.

## Goals

- Keep Rust-first APIs and typed native surfaces.
- Enforce strict app-boundary rules by default.
- Make fallback usage explicit and measurable.
- Grow `metal` toward haxified Rust: Rust-native capability expressed through Haxe constructs,
  metadata/macros, typed facades, and constrained DSLs instead of raw app-side Rust snippets.

For the compiler/API roadmap behind that goal, read
[Metal haxified Rust roadmap](metal-haxified-rust-roadmap.md).

## Select metal contract

```bash
-D reflaxe_rust_profile=metal
```

No profile aliases are supported.

## Boundary policy

In `metal`, strict app boundary mode is enabled by default (`reflaxe_rust_strict`):

- raw app-side `untyped __rust__(...)` is rejected,
- typed framework-owned facades remain allowed,
- `@:rustAllowRaw` does not bypass metal-clean enforcement,
- controlled raw escapes are available only for framework code or scoped authority modules via:
  - `rust.metal.Code.expr(...)`
  - `rust.metal.Code.stmt(...)`

For the DSL admission rules behind that policy, read
[Metal typed DSL authority](metal-typed-dsl-authority.md).

## String contract in metal

`metal` defaults to non-null Rust `String`.

Practical rule:

- `String` cannot be `null` in metal-clean mode.
- Use `Null<String>` when a value is genuinely nullable.
- If you explicitly need portable nullable-string semantics, enable `-D rust_string_nullable`
  and treat that as an intentional fallback contract choice.

Example:

```haxe
// Valid metal-clean code:
var title:Null<String> = null;

// Rejected in metal-clean mode:
var broken:String = null;
```

## Beginner-friendly rule of thumb

If you are new to `metal`, use this decision tree:

1. Need a Rust API/crate from Haxe?
   - Prefer typed `extern` classes/functions (`@:native(...)`) and metadata (`@:rustCargo`).
2. Need a small Rust-only expression/statement in framework code?
   - Use `rust.metal.Code.expr(...)` / `rust.metal.Code.stmt(...)` only behind a typed Haxe API
     in framework code or a narrow owning class tagged with `@:rustAllowRaw`.
3. Need to drop raw `untyped __rust__(...)` in app code?
   - Don’t. `metal` rejects this by default because it bypasses compiler diagnostics and policy checks.
   - `@:rustAllowRaw` is not a workaround here; metal and `@:rustMetal` still reject raw fallback.

This keeps generated code analyzable (fallback counts, contract reports, metal-island checks) while still giving Rust-level control through typed boundaries.

Longer term, a repeated need for `rust.metal.Code` in app code is a signal to add a typed
metal surface, metadata contract, macro, or extern facade. The escape hatch should uncover missing
compiler authority, not become the normal source style.

## Beginner examples

Repository references:

- `examples/metal_first_dataflow` (dedicated metal-only style example)
- `examples/profile_storyboard` + `examples/chat_loopback` (portable/metal side-by-side)

### Good: typed wrapper around a tiny Rust-only expression

Keep raw snippets inside framework/library APIs, then call those APIs from app code.

```haxe
@:rustAllowRaw
class FastMath {
  public static inline function saturatingAdd(a:Int, b:Int):Int {
    return rust.metal.Code.expr("{0}.saturating_add({1})", a, b);
  }
}
```

App code stays fully typed:

```haxe
final total = FastMath.saturatingAdd(x, y);
```

### Avoid: raw app-side injection

```haxe
// Rejected by default in metal strict mode.
untyped __rust__("{0}.saturating_add({1})", x, y);
```

Why this is rejected:

- bypasses compiler-owned policy checks,
- makes fallback diagnostics noisy and harder to act on,
- scatters target-specific code across app modules.

If you need larger Rust blocks, prefer typed `extern` APIs and/or `@:rustExtraSrc` modules.

### Rust value types in fields

`rust.Vec`, `rust.HashMap`, and other native types are Rust values. A method that changes one
(`push`, `pop`, `insert`, marked `@:rustMutating`) changes the value in place when it is called on:

- a local;
- a class field (`b.items.push(x)`, `this.items.push(x)`, `items.push(x)`, nested `a.b.items.push(x)`);
- a static field (`Holder.shared.push(x)`).

The object is evaluated first, then the arguments, then the method runs under the object's write lock.
A field reached through a variable typed as a base class is read, changed, and written back.

Some places would give the method a copy, so the change would be lost. The compiler rejects these with
`[HXRS-FIELD-MUTATING-CALL]`:

- a property read through a getter;
- a nullable (`Null<T>`) field or static;
- an array element;
- a field of an anonymous structure or of `Dynamic`.

Copy the value to a local, call the method on the local, and assign the local back.

### Rust-native wall-clock time

Use Haxe `Date` when you want Haxe stdlib date/calendar semantics. In portable code, `Date`
remains the compatibility-first API and may use hxrt support to preserve that contract.

Use `rust.SystemTime` and `rust.SystemTimeTools` when you are intentionally writing Rust-native
metal code that needs `std::time::SystemTime` / `UNIX_EPOCH` behavior:

```haxe
import rust.SystemTime;
import rust.SystemTimeTools;

final now = SystemTime.now();
final millis = SystemTimeTools.unixMillis(now);
```

`SystemTime` maps directly to Rust stdlib associated items such as
`std::time::SystemTime::now()` and `std::time::SystemTime::UNIX_EPOCH`. `SystemTimeTools`
contains small Haxe-side convenience helpers only; it does not require app-side raw `__rust__`,
hxrt, or a crate-local Rust wrapper.

## Metal lanes in portable projects

Portable projects can still lock specific modules to metal-clean rules with lane metadata.

Canonical lane metadata:

```haxe
@:rustMetal
class CriticalPath {
  public static function run(v:Int):Int {
    return v + 1;
  }
}
```

Compatibility alias:

- `@:haxeMetal` is accepted as an alias for compatibility.
- Prefer `@:rustMetal` in new code.

Behavior in portable:

- tagged modules are treated as strict metal islands,
- dynamic/reflection/raw-fallback blockers error immediately.

## Metal clean vs fallback

- default (`metal` clean): violations are compile errors.
- fallback mode: `-D rust_metal_allow_fallback` downgrades violations to warnings.

Fallback diagnostics are aggregated once per compile with:

- total `ERaw` fallback count,
- affected module count,
- top modules by fallback count.

## Viability summary and artifacts

Warning summary:

```bash
-D rust_metal_viability_warn
```

Deterministic viability artifacts:

```bash
-D rust_metal_viability_report
```

Outputs:

- `metal_report.json`
- `metal_report.md`

## Contract/runtime reports (family tooling)

To emit deterministic contract/runtime planning artifacts:

```bash
-D rust_contract_report
-D rust_runtime_plan_report
-D rust_optimizer_plan_report
```

Outputs:

- `contract_report.json`, `contract_report.md`
- `runtime_plan.json`, `runtime_plan.md`
- `optimizer_plan.json`, `optimizer_plan.md`

`contract_report.*` uses the same profile contract in both `portable` and `metal`. Schema v6 records
legacy source-text native import hits in `nativeImportHits`, user-source typed native usage in
`nativeImportHitsTyped`, admitted typed surfaces in `consumedSurfaces`, and the selected Rust
representation decisions in `nativeRepresentationPlan`; unadmitted `reflaxe.std.*`-style modules
are not treated as native facades just because of their namespace.

`runtime_plan.*` schema v4 separates selected Cargo features from semantic runtime requirements.
`runtimeRequirements` names stable reason kinds such as `dynamic`, `reflection`,
`platform_abstraction`, `nullable_compat`, and `haxe_string_semantics`; `fallbackSummary` states
whether those requirements need `hxrt` or would block a no-runtime contract. Storage-related reasons
are derived from the same typed representation decision used by lowering and clone/reuse logic, while
reflection, exception, and platform-operation checks remain independent semantic requirements.

## Minimal runtime mode (`rust_no_hxrt`)

`metal` can opt into a no-runtime contract:

```bash
-D rust_no_hxrt
```

Effects:

- skips bundled `hxrt` crate emission,
- omits `hxrt` dependency in generated `Cargo.toml`,
- runs a source/typed-AST no-hxrt eligibility gate for known semantic blockers,
- enforces no `hxrt` references in generated code.

Constraints:

- requires `metal`,
- incompatible with `rust_string_nullable`,
- incompatible with `rust_async`,
- incompatible with `rust_hxrt_*` feature-selection defines.

Future portable-facade no-runtime support is tracked separately. It must not be enabled by merely
relaxing this profile check: portable support needs positive facade eligibility fixtures and
deterministic fallback-reason reports that prove no Haxe runtime semantics are required. The current
metal implementation already splits the checks: `NoHxrtEligibilityAnalyzer` rejects known semantic
blockers such as `dynamic`, `reflection`, `anonymous_object`, and `platform_abstraction`; the
generated-code `NoHxrtPass` then rejects any remaining `hxrt` references.
