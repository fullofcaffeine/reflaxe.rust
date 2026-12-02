# Numeric Operators (Rust target)

This target lowers Haxe numeric operators to Rust operators with a few target-specific notes.

## Supported (Int / `i32`)

- `+`, `-`, `*`, unary `-`, `++`, `--`, and their compound assignments → the same Rust operators
- `%` (`OpMod`) → `%`
- `&` (`OpAnd`) → `&`
- `|` (`OpOr`) → `|`
- `^` (`OpXor`) → `^`
- `<<` (`OpShl`) → `x << (count & 31)`
- `>>` (`OpShr`) → `x >> (count & 31)` (arithmetic shift on `i32`)
- `>>>` (`OpUShr`) → `((x as u32) >> (count & 31)) as i32` (logical shift)
- `~x` (`OpNegBits`) → `!x`

Haxe uses only the low five bits of an `Int` shift count. For example, a count of
32 acts as 0, and -1 acts as 31. The compiler folds literal counts; other counts
use a direct Rust bit mask. This preserves the same result in debug and release
builds without a runtime helper. Each operand is evaluated once.

Haxe `Int` addition, subtraction, multiplication, and negation wrap on overflow on
every target (`2147483647 + 1` is `-2147483648`). Rust panics on `i32` overflow in
debug builds and wraps in release builds, so the generated `Cargo.toml` sets
`overflow-checks = false` in `[profile.dev]`: `cargo run`, `cargo test`, and release
builds all give the Haxe result while the Rust stays plain `x + y`. This applies to the
portable and metal profiles alike.

Haxe does not fold `Int` constants that overflow, so code such as
`var x = 2147483647; x + 1`, or arithmetic on a `static inline var` seed, reaches rustc
as constant arithmetic that overflows. rustc's deny-by-default `arithmetic_overflow`
lint would reject it in every build, so the generated crate root allows that lint.

The profile setting cannot help when:

- the generated crate is a member of your own Cargo workspace (Cargo reads profiles
  only from the workspace root manifest; add the setting there);
- you replace the manifest with `-D rust_cargo_toml=<path>` (keep the setting in it);
- you turn overflow checks back on (`overflow-checks = true`, the
  `CARGO_PROFILE_<NAME>_OVERFLOW_CHECKS` environment variable, or `-C overflow-checks`);
- `-D rust_cargo_deps` or `rust_cargo_deps_file` text adds its own `[profile.dev]`
  table (Cargo rejects the duplicate table).

`%` is not covered: `-2147483648 % -1` and `x % 0` panic in every build (Haxe gives
`0` and `NaN`); see haxe_rust-zmxk.

`UInt` keeps the same 32-bit pattern, but both `UInt >>` and `UInt >>>` shift in
zero bits. Haxe's standard `UInt` abstraction supplies that distinction before
Rust lowering. This rule does not change the separate `haxe.Int64` contract:
`haxe.Int64` is a native Rust `i64` with wrapping arithmetic, shift counts use their low
6 bits, and `>>>` shifts in zero bits through `u64`.

## Local assignment values

A Haxe assignment expression returns the assigned value. For primitive locals,
`var result = (value = 7)` writes `value` once and makes `result` equal to 7.
Generated Rust uses a block for this value-producing assignment because a Rust
assignment returns `()`. A discarded assignment stays a direct Rust statement.
This also preserves assignment values produced by inline `UInt` operations.

## Compound assignments

Compound assignments for locals are supported (e.g. `x += y`, `x %= y`, `x <<= 1`,
`x >>>= count`). All three shift assignments use the same count rules as ordinary
shifts. Numeric captured locals save their current value before the right-hand
side runs, so a closure that mutates the same local cannot change that saved
operand. No read borrow is held while that closure runs.

Copy-like numeric array elements support compound assignment plus prefix/postfix `++` and `--`.
`Array<String>` elements also support append assignment (`values[index] += suffix`). Compound
assignment resolves the array, index, and current element before evaluating the RHS, evaluates each
source expression once, and preserves Haxe's assigned-value result through the existing typed array
get/set contract. Statement-position String append moves the new value directly into the array;
expression position clones only because both the array and expression result need ownership.

Class field compound assignments are supported for Copy-like numeric values and for `String` append
(`field += value`). For an effectful RHS, lowering evaluates the receiver once, captures an owned
current value, ends the read borrow, and only then evaluates the RHS. This preserves Haxe behavior
when the RHS mutates the same field without holding a Rust borrow across user code. String append
writes a clone of the new value and returns the assigned value. A local or literal String RHS retains
the direct borrowed-field formatting fast path because that RHS is trivially effect-free and cannot
mutate the receiver.

The same operations work through a base-typed polymorphic reference. Because that Rust value is a
trait object rather than the concrete child storage, lowering evaluates the receiver once, captures
the current value through the generated typed getter before the RHS, and writes through the typed
setter. Numeric prefix/postfix `++` and `--` preserve Haxe's new-value/old-value expression results
through this path as well.

Mutable static fields use the same semantic contract through their generated lazy-cell getter and
setter functions. Copy-like numeric compound assignments, numeric prefix/postfix `++` and `--`, and
`String +=` capture the getter result before the RHS and return the Haxe assigned/old/new expression
value.

Static accessor properties (`static var value(get,set)`) remain distinct from raw static storage.
Haxe's typed AST supplies `get_value` / `set_value` calls for ordinary, compound, prefix/postfix, and
String-append updates, including the setter's returned expression value.

Copy-like anonymous-object fields support compound updates through the typed anonymous get/set
contract. The object and current value are captured before the RHS, and no read borrow crosses RHS
execution.

Current limitation: compound assignment support is still conservative for some complex lvalues,
especially non-Copy array-element operations other than String append and anonymous-object fields.

Fields reached through a `Dynamic` receiver support ordinary runtime get/set, but not compound
assignment or prefix/postfix updates. Their payload type is known only at runtime, so silently
assuming `Int`, `Float`, or `String` would be unsound and a general runtime dynamic-operator layer is
outside the admitted contract. Decode to a typed structure at the boundary, or perform an explicit
`Reflect.field` / typed conversion / `Reflect.setField` sequence when the field is genuinely dynamic.
The compiler reports this boundary as `[HXRS-DYNAMIC-FIELD-OPERATOR]` at the user expression.

## Snapshot coverage

See:

- `test/snapshot/mod_bitwise`
- `test/semantic_diff/int_overflow_wrapping` (also run in debug and release by
  `scripts/ci/check-rust-toolchain-floor.sh`)
- `test/semantic_diff/int_shift_counts`
- `test/semantic_diff/int_shift_compound_effects`
- `test/semantic_diff/int_shift_captured`
- `test/semantic_diff/int_shift_fields`
- `test/semantic_diff/captured_numeric_compound`
- `test/semantic_diff/copy_assignment_value`
- `test/snapshot/array_assignop_index`
- `test/snapshot/class_string_field_assignop`
- `test/semantic_diff/array_index_updates`
- `test/semantic_diff/array_string_element_append`
- `test/semantic_diff/field_compound_rhs_mutation`
- `test/semantic_diff/polymorphic_field_updates`
- `test/semantic_diff/static_property_updates`
- `test/semantic_diff/static_field_updates`
