# Function values

## Why this matters

Portable Haxe code uses function values everywhere (callbacks, iterators, “Lambda”-style helpers, etc.).
The portable contract and proposed `1.0` scope support *passing*, *storing*, and *calling* functions without
requiring application code to model Rust closure traits directly.

## What we support

Current support includes:

- Haxe function types (`A->B`, `(A,B)->C`, etc.) are lowered to:
  - shared runtime function handles (`crate::HxDynRef<dyn Fn(A, B, ...) -> R + Send + Sync>` in generated Rust)
- Haxe function literals (`function(...) ...`) are lowered to:
  - owned closures stored behind that shared function-handle representation
- When a function *value* is expected but the expression is a Rust function item/path,
  the compiler wraps it into the shared function-handle representation automatically.
- `this.method` function values are supported.
  - The compiler captures an owned receiver handle and emits a callable closure with the correct
    Rust receiver dispatch.
- Upstream-style Haxe `dynamic function` members are supported.
  - The compiler lowers them to stored function-value backing fields plus wrapper methods, so both
  `obj.onData = fn` assignment and subclass overrides work.
  - This is the mechanism used by `std/rust/_std/haxe/http/HttpBase.hx`.
- Reusable callback values are supported.
  - Passing the same callback through multiple calls, storing it in locals, and forwarding it
    through higher-order helpers keeps the original Haxe value usable.
- Mutable captured-local callback patterns are supported on the current portable contract.
  - When a closure captures a local or parameter that something reassigns, the compiler stores it in
    a shared cell, so the closure and the function see one value instead of a stale snapshot.
  - Each read takes a copy and releases the cell at once (`n.get_value()`), so an expression that
    reads the variable and then calls something that writes it (`n + bump()`) cannot block.

## How the contract works

- Generated closures still use `move` so they can be stored and passed safely into Rust-owned APIs.
- That does **not** mean ordinary Haxe callback reuse is move-only.
  - The compiler now treats function values as reusable shared handles, so by-value Rust calls and
    local rebindings clone the handle when needed instead of moving the only copy away.
- The public Haxe contract stays callback-shaped.
  - You do not need to opt into `rust.*` APIs or manually model `Fn` / `FnMut` just to write
    normal portable Haxe callbacks.

A closure that returns a captured class, record, or array keeps that value available
for later calls. The compiler clones the shared handle when needed, including when
a block produces the returned value. This also applies to callbacks that return
lexical `this` and to nested callbacks that return an outer captured value.
The clone preserves shared identity; it does
not copy the object contents. An ordinary final local read can still move without
a clone when no later use needs that handle.

## Constraints (important)

The remaining constraints are now narrower than “mutable callbacks might not work”:

- The documented contract is about Haxe function values, not arbitrary Rust closure trait interop.
  - Generated code uses the Rust `Fn` family internally because that is the callable shape the
    backend owns today.
  - If a future Rust-native surface genuinely needs `FnMut` or `FnOnce`, that should be exposed as
    an explicit Rust-first API, not smuggled into the portable contract.
- A mutable Rust borrow (`rust.MutRef`, `rust.MutSlice`, `Borrow.withMut`) of a captured, reassigned
  local is a compile error, `[HXRS-CAPTURED-CELL-MUTABLE-BORROW]`: borrowing a copy would lose the
  write. Copy it to a plain local, borrow that, and write the result back.
- Function values are still subject to the normal portable/native boundary rules.
  - Portable code should use ordinary Haxe function types.
  - Rust-native callback abstractions remain backend-local and must stay explicit.

## Evidence

Decisive semantic fixtures:

- `test/semantic_diff/function_value_mutable_callbacks`
- `test/semantic_diff/closure_capture_mutation`
- `test/semantic_diff/closure_return_shared`
- `test/semantic_diff/closure_block_return`
- `test/semantic_diff/closure_branch_return`
- `test/semantic_diff/closure_return_this_nested`
- `test/semantic_diff/this_method_closure`
- `test/semantic_diff/closure_captured_parameters`, `test/semantic_diff/captured_read_order`, and
  `test/semantic_diff/captured_read_shapes` (reads and writes of one captured variable in one expression)

Shape snapshots:

- `test/snapshot/function_values_basic`
- `test/snapshot/function_values_return`
