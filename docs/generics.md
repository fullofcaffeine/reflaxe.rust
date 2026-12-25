# Generics (reflaxe.rust)

This document defines the **v1** generics story for reflaxe.rust: how Haxe type parameters map to Rust, and what constraints fall out of the runtime model.

## Goals

- Keep generic **type-checking** and **codegen** predictable and Rust-idiomatic.
- Preserve Haxe’s “values are generally reusable” expectations in the default portable runtime model.
- Support generic **interfaces** (traits) and generic **base-class polymorphism** (trait objects).
- Avoid forcing application code to use raw `untyped __rust__()` for basic generic patterns.

## Mapping: Haxe → Rust

### Generic classes

Haxe:
- `class Box<T> { var value:T; ... }`

Rust output shape (conceptual):
- `pub struct Box<T: Clone + Send + Sync> { value: T, ... }`
- `impl<T: Clone + Send + Sync> Box<T> { ... }`

Notes:
- By default, **class-level** type parameters are emitted as Rust generics **with `Clone + Send + Sync` bounds**.
  - This is a pragmatic consequence of the current runtime model (`HxRef<T>` / `HxDynRef<T>`) and
    Haxe’s value reuse semantics: methods often need to return values while borrowing `self`, so
    codegen typically uses `.clone()` for non-`Copy` data.
  - `Send + Sync` keeps generated Haxe reference values compatible with the thread-safe runtime
    handle model.
  - These are generated portable class/interface bounds, not a claim that the opaque
    `rust.HxRef<T>` name makes every possible native `T` thread-safe. `Dynamic` boxing and individual
    native facades can impose additional documented bounds such as `'static`.
- You can override bounds with `@:rustGeneric(...)` on the class:
  - `@:rustGeneric(["T: Clone + Send + Sync + std::fmt::Debug"]) class Box<T> { ... }`

### Generic methods / functions

Haxe:
- `static function id<T>(x:T):T return x;`

Rust output shape (conceptual):
- `pub fn id<T>(x: T) -> T { x }`

Notes:
- For **function-level** generics, reflaxe.rust does **not** add default bounds.
- If a method signature mentions a generated class payload whose type parameter already has bounds,
  codegen propagates those bounds onto the method generic declaration. For example,
  `static function make<T>(value:T):Payload<T>` emits `fn make<T: Clone + Send + Sync>(...)`
  because `Payload<T>` itself requires those bounds.
- The compiler infers a small set of operation-specific bounds from typed method bodies:
  - Copy-like array operations add `Clone` when they reuse an open method parameter.
  - Direct `==` and `!=` operations add `PartialEq` when they compare an open method parameter.
- Comparing two values of `T` with `==` or `!=` needs `PartialEq`. The compiler adds it to the method or class
  and to every generic caller. Numbers, booleans and strings compare by value; objects, arrays, records and
  functions compare by identity, as outside generic code (`test/semantic_diff/generic_equality`).
  An enum value compares its constructor and arguments with `==`, like `Type.enumEq`, inside and outside generic
  code. Haxe leaves this to each target: on JavaScript, two separately made values with arguments are not equal.
- A `Null<T>` is null when it holds no value, and also when it holds a value that is null itself, such as a null
  String, object or `Null<Int>`. If the program gives `T` such a type, the compiler adds the bound
  `T: crate::hx_box::HxNull` and asks the value (`test/semantic_diff/generic_null_values`). Otherwise a null test
  stays `is_none()`.
- Reading, iterating or copying an `Array<T>` needs `Clone`, and `contains`, `remove` and `indexOf` need
  `PartialEq`. The compiler adds these bounds to the function and to its generic callers
  (`test/semantic_diff/generic_array_operations`).
- A generic result typed `Null<T>` is one null, also when `T` is itself nullable: `Map<String, Null<Int>>.get`
  gives null for a missing key and for a stored null (`test/semantic_diff/nullable_in_generics`).
- A framework class written in ordinary Haxe can carry `@:rustInferBounds`. Its bounds then follow from the
  methods that the program keeps, as for application classes. `haxe.ds.List` uses it.
- Storing a value of `T` in `Dynamic` or an anonymous record, or turning it into text, needs the bound
  `T: crate::hx_box::HxBox`. The compiler finds these uses, follows them through generic calls and
  classes, and writes the trait to `src/hx_box.rs` with one implementation for each type the program
  passes. A program without such a use has no `hx_box` module.
  - `static function show<T>(v:T):String return "v=" + v;` prints what Haxe prints for the concrete type.
  - A type that cannot be boxed, such as `rust.Ref<T>`, is rejected at the Haxe call with
    `HXRS-GENERIC-DYNAMIC-VALUE`.
  - Explicit `@:rustGeneric` bounds stay in charge. If they do not allow boxing, text uses Rust's
    `Debug`, and storing the value in `Dynamic` is an error that names the missing bounds. If they allow
    boxing but not text and equality, a boxed generic enum prints an opaque `<Dynamic:...>` text.
  - `-D rust_no_hxrt` has no runtime to box with, so text always uses `Debug` there.
- A `Null<T>` parameter is an `Option<T>` in the generic Rust function. The call converts the argument:
  Haxe `null`, including a null String, object or array, becomes `None`, and any other value becomes
  `Some(value)`. A body that reads such a parameter more than once adds the `Clone` bound.
- Use `@:rustGeneric` to declare other Rust-only bounds explicitly:
  - `@:rustGeneric("T: Clone") static function f<T>(x:T):T return x;`
- Haxe may fully resolve a generic call even when the corresponding Rust argument shape intentionally
  erases the source parameter. For example, `KeyValueIterator<Int,T>` yields shared anonymous records
  and lowers to `Iter<HxRef<Anon>>`, so Rust cannot infer `T` from the argument alone. In that bounded
  case the compiler recovers Haxe's already-specialized call type and emits an explicit Rust type
  argument. This is compile-time lowering; it does not add a phantom payload or runtime type carrier.
- Generic abstract methods are static helper fields in Haxe's typed output. At each call, the compiler
  applies the concrete abstract-owner types before it lowers callback arguments.
- The same call can contain abstract-owner parameters and method-owned parameters. The compiler
  resolves both groups from Haxe's specialized call type.

Evidence:

- `test/snapshot/generic_function_type_params` keeps unconstrained `Option<T>` helpers bare.
- `test/semantic_diff/generic_value_into_dynamic`, `generic_nullable_argument` and
  `generic_value_to_string` compare boxed generic values and their text with Haxe's interpreter, in
  portable and metal.
- `test/semantic_diff/generic_nullable_parameter` does the same for null and non-null `Null<T>` arguments.
- `test/snapshot/generic_helper_payload_bounds` proves helper methods returning/reading a generated
  class payload propagate the payload bounds into the Rust helper signature.
- `test/snapshot/inherited_generic_method_bounds` proves inherited and overridden methods preserve
  generic parameters and the bounds required by their typed bodies.
- `test/snapshot/generic_abstract_callback_specialization` proves concrete owner and method types
  reach callback inputs and results without free Rust type names.
- `test/semantic_diff/array_key_value_iterator_boundary` proves an erased structural parameter still
  preserves the concrete generic call specialization and runtime semantics.

At known thread/task spawn boundaries, the compiler reports borrow-only or dynamically unproven
captures at their Haxe source position. The default `HXRS-SEND-SYNC-WARNING` is advisory;
`-D rust_send_sync_strict` emits `HXRS-SEND-SYNC-ERROR`. This boundary check does not prohibit a
typed non-`Send` native island that stays single-threaded. See
[HxRef Lifecycle and Payload Contract](hxref-lifecycle.md).

### Generic interfaces (traits)

Haxe:
- `interface IGet<T> { function get():T; }`

Rust output shape (conceptual):
- `pub trait IGet<T: Clone + Send + Sync> { fn get(&self) -> T; }`
- `type IGetObj<T> = HxDynRef<dyn IGet<T>>`

Notes:
- Trait methods use `&self`; returning `T` by value implies cloning/copying. We default
  `T: Clone + Send + Sync` for interface type params to keep the surface usable with the runtime's
  shared reference handles.

### Generic base-class polymorphism (trait objects)

When a class has subclasses, reflaxe.rust emits a companion trait `<Base>Trait` for dynamic dispatch:

Rust output shape (conceptual):
- `pub trait BaseTrait<T: Clone + Send + Sync> { ... }`
- `HxDynRef<dyn BaseTrait<T>>` is used where Haxe types a value as `Base<T>`.

When such a class extends another class that has subclasses, its trait takes the parent's trait
as a supertrait, with the parent's type arguments as seen from the child. For example,
`class Wrap<T> extends Box<T>` gives `pub trait WrapTrait<T: ...>: BoxTrait<T> + ...`. `WrapTrait`
declares only what `Wrap` adds: its own field accessors, its new methods, and overrides that return
a narrower type (under a separate `__hx_as_wrap_<method>` name). Inherited members come through
`BoxTrait`. Because of the supertrait, Rust converts a `Wrap<Int>` value to `Box<Int>` by itself
wherever a `Box<Int>` is expected (`test/semantic_diff/class_ancestor_upcast`).

### Inherited method shims

A concrete child still has a Rust method for each method it inherits. For example, if
`Animal.speak()` calls `this.sound()` and `Dog` overrides `sound()`, calling `Dog.speak()`
must produce the dog's sound. The compiler puts the body of `speak` on `AnimalTrait`.
Both concrete methods call that default body. Its call to `self.sound()` selects the
implementation for the actual animal. This also works through a base or interface reference.

A public method can share its body when it calls ordinary methods on `this` through the
same class trait and has no other receiver use. The compiler keeps concrete bodies that
access fields, capture or pass on `this`, or need a specialized signature. This includes
explicit Rust lifetime parameters from `@:rustGeneric`, even on a method with no Haxe type
parameters. A call to `super.method()` still runs the named ancestor's body on the current
receiver, so calls inside that body can reach child overrides.

A body emitted in the child module can still call private base helpers through crate-private
Rust access. When the body passes `this` to an interface parameter, the compiler converts
the receiver to that interface.

Generic method parameters and bounds are part of this inherited contract. The generated class trait,
its base implementation, and each subclass implementation use the same required bounds. The compiler
combines bounds inferred from emitted overrides, even when an override renames its type parameter.
Each concrete method keeps only the bounds required by its own body.

Rust trait objects cannot call a generic method directly. Generated generic class-trait methods use
`where Self: Sized`, so call them through a concrete class value. Other non-generic methods remain
available through a value typed as the base class.

Evidence:

- `test/snapshot/inheritance_inherited_method`
- `test/semantic_diff/inherited_shared_body`
- `test/snapshot/inherited_generic_method_bounds`
- `test/snapshot/super_method_call`
- `test/semantic_diff/inherited_interface_self_coercion`
- `test/semantic_diff/virtual_dispatch`

## Concrete superclass specialization

A non-generic subclass may concretely instantiate a generic base:

```haxe
class StringBox extends Box<String> {}
```

reflaxe.rust specializes inherited physical fields, constructor parameters/bodies, inherited method
signatures, accessors, and base-trait implementations before emitting the subclass. Multi-level
chains compose their arguments as well: `Leaf extends Mid<String>` plus
`Mid<T> extends Base<Array<T>>` emits `Base<Array<String>>` surfaces for `Leaf`.

This is compiler-owned typed lowering. The generated child contains direct concrete Rust types; it
does not add runtime type erasure or an `hxrt` specialization layer.

Evidence:

- `test/semantic_diff/generic_base_specialization`
- `test/snapshot/generics_inheritance` (open `Sub<T> extends Base<T>` parameters remain generic)

## Concrete inherited-interface specialization

Haxe also inherits interface conformance through a generic superclass:

```haxe
class Source<T> implements ValueSource<T> {}
class StringSource extends Source<String> {}
```

The emitted `StringSource` has its own physical Rust storage type, so reflaxe.rust emits
`ValueSource<HxString>` for that concrete child rather than assuming the superclass's trait impl can
apply to a different `HxCell` type. Interface type arguments are composed across multiple
superclass levels and interface-parent edges before Rust lowering.

This uses the same compile-time typed substitution model as concrete superclass specialization. It
does not add runtime interface registries, erased adapters, or new `hxrt` behavior.

Evidence:

- `test/semantic_diff/generic_interface_specialization`
- `test/snapshot/generics_interface` (open `Box<T> implements IGet<T>` remains generic)

## Phantom type parameters (`PhantomData`)

Rust rejects unused type parameters on structs.

If a class has type parameters but none of them appear in instance fields, reflaxe.rust injects:
- `__hx_phantom: std::marker::PhantomData<T>` (or a tuple for multiple params)

This is internal codegen detail; it has no Haxe-visible API impact.

## Constructor initialization and `Default`

Rust requires every struct field to be initialized.

To avoid requiring `T: Default` for common generic patterns (e.g. `class Box<T> { var value:T; }`), reflaxe.rust performs a conservative optimization:

- If the constructor body starts with one or more assignments like:
  - `this.value = value;`
- Those leading assignments are lifted into the struct literal used during allocation.
- For a class with a field of type `T`, code that comes first and does not use `this` runs before the
  object is made. `var data:Dynamic = haxe.Json.parse(text); value = data.value;` therefore works.

This keeps generic classes usable without introducing unsafe initialization.

## Current limitations (v1)

- `Array<Null<T>>` and `Map<String, Null<T>>` do not yet work when the caller gives a type that holds its own null,
  such as `String` in portable. `Null<T>` alone works. Tracked by `haxe_rust-au1k`.
- A function declared inside another function cannot have type parameters: a Rust closure has one type.
  The compiler reports `HXRS-LOCAL-GENERIC-FUNCTION`. Make it a static function of the class.
- Call generic instance methods through concrete class values. Calls through polymorphic base-class
  values remain unsupported and are tracked by `haxe_rust-1adt`.
- Some patterns that depend on Rust lifetimes (borrowing across scopes) must be expressed using `rust.Ref<T>` / `rust.MutRef<T>` and scope-based helpers (see `docs/metal-profile.md`).
- Generic trait-object and lifetime-heavy designs remain conservative when they require Rust lifetime
  relationships Haxe cannot express directly.
