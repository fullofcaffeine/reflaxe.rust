# Value structs (`@:rustStruct`)

Status: experimental (haxe_rust-s67v). Works in the portable and metal profiles.

## Why

A Haxe class instance is a reference. Two variables can point to the same object, `==` compares
references, and a class value can be `null`. To keep those rules, this compiler turns every class
into a shared, locked reference (`HxRef<T>`): an `Arc`, a lock, and a heap allocation for each
object, and a lock for each field read.

That cost is wrong for small value types such as vectors, points, colors, or ranges. Rust uses a
plain `Copy` struct for these. Each value lives inline, and reads are free.

## What

Put `@:rustStruct` on a `final class` whose fields are all `final`:

```haxe
@:rustStruct final class Vec2 {
	public final x:Float;
	public final y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	public function add(o:Vec2):Vec2 {
		return new Vec2(x + o.x, y + o.y);
	}

	public function toString():String {
		return "(" + x + ", " + y + ")";
	}
}
```

The compiler emits the Rust you would write by hand:

```rust
#[derive(Clone, Copy, Debug)]
pub struct Vec2 {
    pub x: f64,
    pub y: f64,
}

impl Vec2 {
    pub fn new(x: f64, y: f64) -> Self { /* ... */ }
    pub fn add(self, o: crate::vec2::Vec2) -> crate::vec2::Vec2 { /* ... */ }
}
```

The struct has no `HxRef`, no lock, and no runtime type id. Methods take `self` by value. An
`Array<Vec2>` stores the values inline, and so does a field of an ordinary class. A program built
only from struct values can compile under metal with `-D rust_no_hxrt`, which removes the runtime
crate completely.

The program output is the same as on other Haxe targets. Every field is final and the class has
no subclasses, so a copy and a shared reference behave the same way. The exceptions are operations
that observe identity, and the compiler rejects those (see below).

## Rules

A `@:rustStruct` class must:

- be declared `final class`, with no `extends`, no `implements`, and no type parameters;
- have only `final` fields, each of type `Int`, `Float`, `Bool`, or another `@:rustStruct` class
  (never `Null<T>`, `String`, arrays, or itself). Computed `(get, never)` properties are allowed;
  they have no storage;
- have a constructor that assigns every field exactly once, through top-level
  `this.field = value;` statements that do not read `this`. A field initializer such as
  `public final tag:Int = 7;` counts as that field's assignment.

Methods can read fields, call other methods, and return new values. A constructor can validate its
arguments and `throw` before it assigns the fields. `@:rustDerive` takes one parameter, a trait name or
an array of names, and can add `PartialEq`, `PartialOrd`, `Eq`, `Ord`, or `Hash`. The compiler checks
Rust's rules for them: `Eq` and `PartialOrd` need `PartialEq`, `Ord` needs `PartialOrd` and `Eq`,
`Eq`, `Ord`, and `Hash` are not possible with a `Float` field, and a nested struct field needs the
same derive.

The compiler rejects these uses of a struct value, with error `HXRS-RUST-STRUCT-USE` at the exact
source position:

| Rejected | Why | Do this instead |
| --- | --- | --- |
| `a == b`, `a != b` | Haxe compares class instances by identity | Compare fields. In metal, add `@:rustDerive("PartialEq")` to compare field by field. |
| `array.indexOf`, `lastIndexOf`, `contains`, `remove` | They compare by identity | Search by field. Metal with `PartialEq` allows them. |
| `null`, `Null<Vec2>`, `?v:Vec2`, `var last = array.pop()`, `map.get(k)` | A struct has no null value | Check the length first and read `array[i]`. `array.pop();` as a statement is fine. |
| Storing it as `Dynamic`, `Any`, an anonymous structure, or a generic `T` (also inside an array, as a constructor argument, through an `if`/`switch` result, or with `Reflect.field`), or turning a `Dynamic` value into a struct | These need class identity | Keep the concrete type. |
| `Map<K, Vec2>`, user generic classes and functions, enum payloads | Generic code may compare or box the value | Use `Array<Vec2>` or a field of an ordinary class. |
| `trace(v)`, `Std.string(v)` or `"text" + v` without `toString` | String conversion uses Dynamic | Add `toString():String`; the compiler calls it directly. |
| `Std.isOfType`, `Type.*`, `Reflect.*`, `throw`, `catch (e:Vec2)` | They test the runtime class | The static type is already known. |
| Reassigning a struct local that a closure captures | It would need a shared runtime cell | Copy the value into a new local for the closure. |
| A struct field of an ordinary class not assigned before the constructor's first use of `this` (or a class with no constructor) | The object could be seen before the field has a value | Assign struct fields before calling methods or `super(...)`; statements that do not use `this` (validation, local variables) may come first. |
| `array.resize(n)`, `array.indexOf`/`lastIndexOf`/`contains`/`remove` | Resizing creates null elements; searching compares identity | Use `splice` to shorten an array. Metal with `PartialEq` allows the searches. |
| An abstract over a struct (`abstract Pos(Vec2)`) | Not supported yet | Wrap the struct in another struct or a function. |

Declaration errors use `HXRS-RUST-STRUCT-SHAPE`.

## Performance notes

- A struct value costs the same as the handwritten Rust struct: no allocation, no lock, no clone.
- A local `Array<T>` that never gets a second name is a plain `Vec<T>` (see `docs/array.md`), so a
  loop over such an array of structs runs like handwritten Rust (the particles benchmark matches
  idiomatic Rust). Other arrays are the shared Haxe array (`hxrt::array::Array<T>`), where each
  element access takes the array's lock. Writing past the end of an array of structs throws, because
  Haxe would fill the gap with `null`.
- In metal, `rust.Vec<Vec2>` stores structs in a native `Vec`: `push`, `isEmpty`, `clone`, and
  `for (p in vec)` (as `vec.iter().copied()`) work. The generic `rust.VecTools` helpers and
  `rust.Vec.of` are not available for structs yet, and `for` over a `rust.Vec` needs the runtime, so
  it is not available with `rust_no_hxrt`. In-place updates of struct elements are haxe_rust-pfb4.

## Not yet supported

Mutable fields and `&mut self` methods (haxe_rust-pfb4), traits, operator overloading, and abstracts
over a struct (haxe_rust-ps8c), generic structs, enum payloads (haxe_rust-bnmn), `Null<T>` as
`Option<T>`, and `UInt` and `enum abstract` fields. Struct methods can call `Math` functions, also
with `rust_no_hxrt` (except `Math.random`, which uses the runtime).

Evidence: `test/snapshot/rust_struct_value` (portable and metal, output equal to `haxe --interp`),
`test/semantic_diff/rust_struct_value` (enforces the interpreter comparison),
`test/positive/metal_no_hxrt_struct`, and the `test/negative/rust_struct_*` cases in
`scripts/ci/check-metal-policy.sh`.
