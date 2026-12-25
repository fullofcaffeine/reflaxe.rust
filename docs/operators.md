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

`-2147483648 % -1` gives `0`, as in Haxe. `x % 0` on `Int` throws "Division by zero", which a program
can catch as a `String` or a `haxe.Exception`. This differs from Haxe's interpreter, which gives `NaN`: no
`Int` can hold that value in Rust. A divisor that is only known when the program runs lowers to
`hxrt::math::int_remainder(x, y)`. A literal divisor other than `0` and `-1` keeps `x % y`. With
`-D rust_no_hxrt` there are no exceptions, so a zero divisor still panics. `Float` remainders give `NaN`,
as in Haxe.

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

## Operators on `Dynamic` values

Code that handles parsed JSON often uses operators on `Dynamic` values: `total += item`,
`data.price * data.qty`, `data.qty > 2`, `Std.int(json.price)`, `d += 1`. These lower to runtime
helpers in `hxrt::dynamic`, which look at the payload when the program runs, as Haxe does:

- `+` concatenates when either side holds a String. Otherwise it adds two Ints as an Int (wrapping),
  a native `haxe.Int64` and an Int or Int64 as an Int64, and any other two numbers as a Float.
- `-`, `*`, `/`, `%` read both operands as Float, because Haxe types them as `Float`. Bitwise
  operators and shifts read them as Int (a Float payload is truncated).
- `<`, `<=`, `>`, `>=` compare numbers (Int, Float, and Int64) by value, strings by text, and Bools
  with `false` before `true`; two nulls or the same object are equal. A null and a value, operands of
  different kinds (a String and a number), or NaN have no order, so the comparison is `false`.
- `==` compares an Int and a Float by value (`3 == 3.0`), as Haxe does.
- `x op= value` with a numeric `x` reads the Dynamic value as `x`'s type. An `Int` target truncates a
  Float value toward zero, as static Haxe targets do (`--interp` keeps the Float).
- `d op= value`, `d++`, and `d--` on a Dynamic `d` become `d = d op value`. The target must have no side
  effects (a local, a field of a local or of `this`, an element at a side-effect-free index); anything
  else is a compile error. `+=`, `-=`, `*=`, `%=`, `++`, and `--` keep an Int an Int (wrapping), so
  counter loops behave as in Haxe; `/=` gives a Float.
- Haxe types the value of `d++`, `++d`, and `-d` as `Float`. Used as a value, it is read as a Float:
  `Std.isOfType(d++, Int)` is `false`, and `++d` on a String payload throws (`--interp` gives `a1`).
- `Std.int(d)` and a conversion of a Dynamic to `Int` truncate a Float payload toward zero; a
  conversion to `Float` widens an Int.

The helpers borrow their Dynamic operands, so a Dynamic local stays usable in loops, closures, and
later expressions. A native `haxe.Int64` payload takes part as a number (the interpreter's Int64 is an
object, so it throws or compares by identity instead). A payload that does not fit the operation throws a Haxe exception that `try` /
`catch` can catch. A null arithmetic operand throws `Null Access`, and `Std.int(null)` throws too,
because the result type is a non-null `Int` (`--interp` returns `null`). The exception messages are not
the same text as `--interp` prints.

Fields reached through a `Dynamic` receiver support ordinary runtime get/set, but not compound
assignment or prefix/postfix updates. Decode to a typed structure at the boundary, or perform an
explicit `Reflect.field` / typed conversion / `Reflect.setField` sequence when the field is genuinely
dynamic. The compiler reports this boundary as `[HXRS-DYNAMIC-FIELD-OPERATOR]` at the user expression.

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
