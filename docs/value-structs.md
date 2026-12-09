# Value structs (`@:rustStruct`)

Status: experimental (haxe_rust-s67v). Works in the portable and metal profiles. Mutable fields are
metal only (haxe_rust-pfb4, see [Mutable fields in metal](#mutable-fields-in-metal)). The compiler also
lowers some classes without the metadata the same way (haxe_rust-bvhj, see
[Inferred value structs](#inferred-value-structs)), including classes with enum fields, as `Clone`
structs (haxe_rust-weqr, see [Structs with enum fields](#structs-with-enum-fields)).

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

## Inferred value structs

You often do not need `@:rustStruct`. When an ordinary class has the shape of an immutable value
struct and the program never uses it in a way that could tell a copy from a shared reference, the
compiler emits the same plain `Copy` struct by itself:

```haxe
class Vec2 { // no metadata, not even `final class`
	public final x:Float;
	public final y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	public function add(o:Vec2):Vec2 {
		return new Vec2(x + o.x, y + o.y);
	}
}
```

The generated Rust is exactly what an explicit `@:rustStruct` class (without `@:rustDerive`) gets:
`#[derive(Clone, Copy, Debug)]`, no `HxRef`, methods that take `self` by value. The program output does
not change, because every field is `final`: a copy and a shared reference can only differ when code
looks at identity, `null`, Dynamic storage, or the runtime class.

A class is inferred when all of these hold:

- It is declared in your application sources (not in a library or the framework), it is not the main
  class, and it has a constructor and at least one field.
- Its fields follow the [rules](#rules) above, with more field types: only `final` fields of type `Int`,
  `Float`, `Bool`, an enum abstract over one of those, a plain enum (see
  [below](#structs-with-enum-fields)), or another value struct, each assigned once by a straight-line
  constructor that does not read `this`. In portable, `String`, `Null<String>`, and an enum abstract
  over `String` are allowed too; in metal (or with `-D rust_string_non_nullable`) a field that holds a
  `String` keeps the class shared (see below). Computed `(get, never)` properties are allowed.
- No class of the program extends it, it extends no class, and it implements no interface. It has no
  type parameters, no dynamic or async methods, and none of `@:keep`, `@:expose`, `@:rtti`, `@:native`,
  `@:coreApi`, `@:generic`, or any `@:rust...` metadata.
- No use in the application breaks a rule of the [use table](#rules) above: no `==`/`!=`, no
  `indexOf`/`lastIndexOf`/`contains`/`remove`, no `null`, no Dynamic/`Any`/anonymous/generic storage
  (also `Map` values, generic functions, and a generic call whose result is the class), no enum
  payload, no `Std.isOfType`, casts, `Type.*`, or `Reflect.*`, no `throw`/`catch`, no reassigned
  captured local, no string conversion without its own `toString():String`, and no write by index that
  could grow an array (see below).
- No library or framework declaration names it, and no `Type.resolveClass("Vec2")` names it.
  `Type.resolveClass` with a computed name, or any use of `haxe.Unserializer`, can reach every class,
  so it turns inference off for the whole program.

Where an explicit `@:rustStruct` class would get a compile error, an unannotated class simply stays an
ordinary shared class. A class whose field holds a class that stays shared also stays shared.

To see the decisions, build with `-D rust_value_struct_inference_report`. The generated crate then has
`value_struct_inference.txt`, with one line for each inferred class and one for each class that had the
shape but was kept, with the first reason and its source line:

```text
accepted|Vec2|src/Vec2.hx:1|emitted=true
rejected|Ticket|use|src/Main.hx:12|`==` and `!=` compare Haxe class instances by identity, ...
```

To turn inference off, build with `-D rust_no_inferred_value_structs`.

### Structs with enum fields

An inferred class can also hold enum abstracts and plain Haxe enums (haxe_rust-weqr). An enum qualifies
when it has no type parameters, is not extern, and every constructor argument is an `Int`, `Float`,
`Bool`, an enum abstract over one of them, or another such enum (not `Null<T>`). These values are
immutable and have no identity, so a copy and a shared reference still behave the same way. A Haxe enum
lowers to a Rust enum that is `Clone` but not `Copy`, so such a class becomes a `Clone` struct:

```haxe
enum abstract Level(Int) to Int {
	var Basic = 1;
	var Gold = 2;
}

enum Status {
	Open;
	Blocked(code:Int);
}

class Task {
	public final id:Int;
	public final status:Status;
	public final level:Level;

	public function new(id:Int, status:Status, level:Level) {
		this.id = id;
		this.status = status;
		this.level = level;
	}

	public function withStatus(next:Status):Task {
		return new Task(id, next, level);
	}
}
```

```rust
#[derive(Clone, Debug)]
pub struct Task {
    pub id: i32,
    pub status: crate::status::Status,
    pub level: i32,
}

impl Task {
    pub fn with_status(&self, next: crate::status::Status) -> crate::task::Task {
        crate::task::Task::new(self.id, next, self.level)
    }
}
```

How it differs from a `Copy` struct:

- Methods borrow `&self`, and a call passes a borrow (`Task::describe(&a)`). Inside a method, `this` as
  a whole value is `self.clone()`; a closure that reads `this` gets its own clone.
- A value that the program reads again later is cloned (`label(a.clone())`); its last use moves it, as
  for a String local. A non-`Copy` field of a local, a parameter, `this`, or an element of a local `Vec`
  is cloned where it is stored (`self.status.clone()`); a field of a temporary (a call result, an
  element of a shared array) moves out of it.
- An enum abstract over `Int`, `Float`, or `Bool` is that Rust scalar, so a class with only scalars and
  such fields stays a `Copy` struct. A struct that holds a `Clone` struct is a `Clone` struct.
- Every rule of the use table still applies, so a class that is compared, set to `null`, stored as
  Dynamic, reflected, or written past the end of an array stays a shared class.

**Strings.** In portable, a struct may hold `String` and `Null<String>` fields, an enum abstract over
`String`, or an enum with a `String` in a constructor argument. A portable `String` is
`hxrt::string::HxString`, shared immutable text, so copying one is a reference-count increment. A DTO
with an `Int`, two `String` fields, and an enum abstract over `String` (200,000 values, 10 rounds,
release build, fewest retired instructions of 3 runs, each including the same setup) measured against
the same class kept shared:

| Use | Portable struct | Portable shared class | Metal struct | Metal shared class |
| --- | --- | --- | --- | --- |
| Create values and store them in an array | 2,183M | 3,007M | 2,498M | 3,312M |
| Iterate a shared array and pass each element to a function | 1,639M | 1,815M | 7,304M | 3,549M |
| Read fields of shared-array elements by index | 582M | 813M | 1,204M | 1,430M |
| Build new values from old ones | 1,202M | 1,511M | 1,270M | 1,751M |
| Pass a local that is used again | 1,577M | 1,879M | 5,285M | 3,636M |

In metal a `String` is a Rust `String`, so each copy allocates, and the struct loses where elements are
copied out of an array or a local is passed again. A class that holds a String therefore stays shared in
metal, and in portable code built with `-D rust_string_non_nullable` (the report says `holds a String`) until metal passes such values by reference instead of
copying them (`haxe_rust-rs4h`).

A record with an `Int`, an enum abstract over `Int`, and a plain enum with `Int` payloads (same program
and measurement) is faster as a Clone struct in every use: create and store 48 ms vs 134 ms, local `Vec`
7 vs 171, iterate a shared array 15 vs 103, shared-array index reads 35 vs 88, build new values 43 vs
178, pass a reused local under 1 vs 112 (Clone struct vs shared class). Cloning such an enum copies a few
bytes and allocates nothing.

Explicit `@:rustStruct` classes keep the `Copy`-only field rule.

A write by index into an array that holds the class (`a[i] = v`) keeps it a shared class, because
Haxe fills a gap past the end with `null`, which a struct value does not have. Two writes cannot land
past the end and are allowed: a read-modify-write of a local array (`ps[i] = ps[i].add(d)`, with a
constant index or a local that is never reassigned) and an append (`ps[ps.length] = v`). Both also need
that no array of the class is shortened anywhere in the program (`pop`, `shift`, `splice`). Writes into
an array held in a field (`this.items[i] = v`) keep the class. Grow arrays with `push` when in doubt.

## Mutable fields in metal

In the metal profile, a `@:rustStruct` class can also declare `var` fields:

```haxe
@:rustStruct final class Particle {
	public var pos:Vec2;
	public var vel:Vec2;

	public function new(pos:Vec2, vel:Vec2) {
		this.pos = pos;
		this.vel = vel;
	}

	public function step(dt:Float):Void {
		pos.x += vel.x * dt;
		pos.y += vel.y * dt;
	}
}
```

```rust
impl Particle {
    pub fn step(&mut self, dt: f64) {
        (*self).pos.x = (*self).pos.x + (*self).vel.x * dt;
        (*self).pos.y = (*self).pos.y + (*self).vel.y * dt;
    }
}

// ps[i].step(dt) in a loop over a local array:
crate::particle::Particle::step(&mut ps[i as usize], dt);
```

A method that changes a field of `this`, directly or through a nested struct field or another
mutating method, takes `&mut self`. The compiler finds these methods itself. `@:rustMutating` on a
method is an assertion: the build fails if the method changes nothing.

A write to a copy that is never read again (`var p = ps[0]; p.x = 50;` without storing `p` back)
makes rustc warn that the value is never read, which usually points at a missing write-back.

**These values follow Rust value semantics, not Haxe reference semantics.** Assigning a struct,
passing it to a function, returning it, storing it in an array, and reading `array[i]` all make a
copy, and changing one copy does not change the others:

```haxe
var a = new Vec2(1, 1);
var b = a;
b.x = 99;        // a is still (1, 1); other Haxe targets would print (99, 1)
var first = ps[0];
first.x = 50;    // ps[0] is unchanged until you store it back: ps[0] = first;
```

That is why the portable profile rejects mutable struct fields (`HXRS-RUST-STRUCT-SHAPE`).

You can change a value in place through:

- a struct local (`v.x = 1`, `v.pos.x += 1`, `v.step(dt)`);
- `this` inside a struct method;
- an element of a local array that stays a plain `Vec` (see `docs/array.md`): `ps[i].x = 1`,
  `ps[i].pos.y *= 0.5`, `ps[i].step(dt)`. The index of a `+=`-style update or `++`/`--` must be a
  local, a constant, or arithmetic on them.

Every other place is rejected with `HXRS-RUST-STRUCT-USE`, because the change would land in a copy
and be lost:

| Rejected | Do this instead |
| --- | --- |
| A struct parameter (`function f(p:Vec2) p.x = 1`) | Copy it into a local: `var q = p;` |
| The variable of `for (p in ps)` | Index the array: `ps[i].x = 1` |
| An element of an array that is passed, returned, captured, or has a second name | Copy the element out, change it, and store it back |
| A struct field of a class instance (`holder.pos.x = 1`) or a static struct field | Assign a whole new value: `holder.pos = new Vec2(...)` |
| A temporary, such as a call result (`make().x = 1`) | Store it in a local first |
| A struct local that a closure captures | Copy it into a new local for the closure |
| A mutating method used as a value (`var f = v.step`) | Call it directly |
| An `inline` mutating method | Remove `inline`: Haxe would inline it on a copy |
| A closure that reads `this` inside a mutating method | Copy the fields it needs into locals first |
| A mutating `toString` | Keep `toString` read-only: string conversion works on a copy |
| Changing a struct local inside `catch`, or reading one there that the function changes elsewhere | Copy the value into a local before the `try` statement; store the new value after it |

Performance: the metal particles workload with an in-place `ps[i].step(dt)` loop runs within about
1.1x of the handwritten Rust loop `for p in &mut ps { ... }` (haxe_rust-pfb4). The remaining gap is
the bounds check of indexed access.

## Performance notes

- A struct value costs the same as the handwritten Rust struct: no allocation, no lock, no clone.
- A local `Array<T>` that never gets a second name is a plain `Vec<T>` (see `docs/array.md`), so a
  loop over such an array of structs runs like handwritten Rust (the particles benchmark matches
  idiomatic Rust). Other arrays are the shared Haxe array (`hxrt::array::Array<T>`), where each
  element access takes the array's lock. Writing past the end of an array of `@:rustStruct` values
  throws, because Haxe would fill the gap with `null`. Inference never accepts a class for which such
  a write could happen.
- In metal, `rust.Vec<Vec2>` stores structs in a native `Vec`: `push`, `isEmpty`, `clone`, and
  `for (p in vec)` (as `vec.iter().copied()`) work. The generic `rust.VecTools` helpers and
  `rust.Vec.of` are not available for structs yet, and `for` over a `rust.Vec` needs the runtime, so
  it is not available with `rust_no_hxrt`. In-place updates of `rust.Vec` elements are not available
  yet; use a local `Array` (a plain `Vec`) for those.

## Not yet supported

String fields in inferred structs (see [Structs with enum fields](#structs-with-enum-fields)), `Null<T>`
fields and enum payloads in inferred structs, plain (non-enum) abstracts as fields, mutable fields outside metal, in-place updates of class-instance fields, shared-array elements, and
`rust.Vec` elements, an explicit `iter_mut` loop and `rust.MutRef` struct parameters, mutable structs
in `@:rustMetal` islands of portable builds (all follow-ups of haxe_rust-pfb4), traits, operator overloading, and abstracts
over a struct (haxe_rust-ps8c), generic structs, enum payloads (haxe_rust-bnmn), `Null<T>` as
`Option<T>`, and `UInt` and `enum abstract` fields. Struct methods can call `Math` functions, also
with `rust_no_hxrt` (except `Math.random`, which uses the runtime).

Evidence: `test/snapshot/inferred_value_struct` and the `test/semantic_diff/inferred_value_struct*`
cases (inference: accepted classes, one rejection per rule, and a computed `Type.resolveClass` name),
`test/snapshot/inferred_clone_value_struct` (portable and metal) and
`test/semantic_diff/inferred_clone_value_struct` (Clone structs with enum fields; String-holding classes
are in `inferred_value_struct_rejected`),
`test/snapshot/rust_struct_value` (portable and metal, output equal to `haxe --interp`),
`test/semantic_diff/rust_struct_value` (enforces the interpreter comparison),
`test/snapshot/rust_struct_mutable` (metal: in-place updates and copy semantics),
`test/semantic_diff/rust_struct_mutable` (metal, compared with the interpreter),
`test/positive/metal_no_hxrt_struct`, `test/perf/particles_mutable`, and the `test/negative/rust_struct_*` cases in
`scripts/ci/check-metal-policy.sh`.
