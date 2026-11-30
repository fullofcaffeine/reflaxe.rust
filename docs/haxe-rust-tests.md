# Haxe-Authored Rust Tests (`@:rustTest`)

`reflaxe.rust` supports authoring Rust test cases directly in Haxe.

## Why

- Keep tests in typed Haxe alongside app/compiler code.
- Still run through native `cargo test` and Rust tooling.
- Avoid maintaining duplicate test logic in `native/*.rs`.

## What

Annotate a `public static` method with `@:rustTest`:

- Method must have **zero parameters**.
- Return type must be **`Void`** or **`Bool`**.
  - `Void`: wrapper passes when the method completes without throw/panic.
  - `Bool`: wrapper emits `assert!(...)`.

Supported metadata forms:

- `@:rustTest`
- `@:rustTest("custom_name")`
- `@:rustTest({ name: "custom_name", serial: false })`

Default behavior:

- Wrapper name is generated from class + method (snake_case).
- `serial` defaults to `true` (shared lock to avoid stateful-test races).

## How it is emitted

During compilation, the backend collects `@:rustTest` methods and emits:

- `#[cfg(test)] mod __hx_tests` in `main.rs`
- One Rust `#[test]` wrapper per Haxe test method
- Optional shared `OnceLock<Mutex<()>>` lock for serialized tests

The application does not have to call the test class. `cargo hx test` supplies `-D rust_test_build`.
The compiler then finds candidate modules below the main class source root. Haxe types these
candidates. The compiler keeps methods whose typed metadata contains `@:rustTest`. Comments, string
literals, and inactive `#if` branches do not make a module a test root. Thus, a fake `__link()`
method is not necessary.

An ordinary build does not enable this discovery and does not retain an unreferenced test module.
If a custom test command invokes Haxe directly instead of using `cargo hx test`, add
`-D rust_test_build` to that test-only HXML or command.

Wrapper call shape:

- `crate::<module>::<Type>::<method>()`

This is why tests must live in **non-main classes** (the main class emits free functions, not an impl type).

## Boundary notes

- Tests remain fully typed in Haxe.
- No app-side `__rust__` is required.
- In a test build, loading a test module follows Haxe's normal DCE rules. Public sibling fields in
  that module can remain generated. The old application link call had the same effect. Unrelated
  modules stay dead.
- Failures propagate as normal Rust test failures (`panic` / failed assert), so CI output stays native and familiar.

## Example references

- `examples/profile_storyboard/StoryboardTests.hx` contains a didactic `@:rustTest` HaxeDoc reference
  that documents `name`/`serial` metadata usage in-place.
- `examples/bytes_ops/BytesTests.hx` is a focused runtime-behavior suite.
- `examples/chat_loopback/ChatTests.hx` and `examples/tui_todo/TuiTests.hx` show larger real-app suites
  using the same contract.
