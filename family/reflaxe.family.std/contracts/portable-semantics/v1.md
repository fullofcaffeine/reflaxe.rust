# Portable Semantics Spec v1

Spec ID: `portable-semantics-v1`  
Status: Active  
Baseline: Haxe `4.3.7` portable-eligible stdlib surface  
Canonical implementation target: `reflaxe.rust` (`portable` contract)

This document defines the normative portable semantics contract for `reflaxe.rust`.

## Scope

This spec applies when code stays on portable-contract surfaces:

- Haxe language + portable-eligible stdlib/application code
- no `rust.*` imports in portable-contract modules
- no raw target injection in portable-contract modules

Portable surface membership is governed by `test/portable_allowlist.json`.

## Normative rules

### 1) Null and string behavior

1. `Std.string(null)` must produce the non-null text `"null"`, including when the input is
   already typed as `String`. Checking printed output alone is insufficient: the result must
   compare unequal to `null`, compare equal to `"null"`, and have length four.
2. String concatenation with `null` must preserve portable `"null"` semantics.

Conformance fixtures:

- `test/semantic_diff/null_string_concat`

### 2) Exception flow and typed catches

1. `throw` / `try` / `catch` must preserve typed + dynamic catch behavior seen in `--interp`.
2. Catch ordering must match Haxe semantics.
3. Throwing a concrete emitted instance and catching its base class or implemented interface must
   follow the Haxe subtype relation on the supported non-generic hierarchy slice.

Conformance fixtures:

- `test/semantic_diff/exceptions_typed_dynamic`
- `test/semantic_diff/typed_catch_interface`
- `test/semantic_diff/typed_catch_subclass`

### 3) Core dispatch and mutable-lvalue semantics

1. Base-typed values must dispatch overridden methods from derived implementations.
2. Calls from base methods into overridable methods must preserve dynamic dispatch behavior. This
   includes the abstract methods of an abstract class, whether the call comes from the class's own
   methods, from code holding the base type, or through an interface whose method the abstract class
   leaves to its subclasses. The abstract class gets a stub that throws; it is never reached, because
   an abstract class has no instances and each concrete subclass implements the method.
3. A concrete or multi-level generic superclass instantiation must specialize inherited storage,
   constructor behavior, method signatures, and base-typed dispatch without leaking free type
   parameters into generated Rust.
4. Generic interfaces inherited through a superclass chain must be implemented on the concrete
   child storage type with composed interface arguments; interface-parent specialization follows
   the same rule. An inherited method must upcast `this` when an interface-typed parameter requires
   it. Compiler-generated child shims must retain access to private static helpers from the base
   method body without making those helpers public outside the crate.
5. Concrete and base-typed field compound assignments must evaluate the receiver once, capture an
   owned current value before the RHS, end any read borrow before user code runs, and preserve Haxe
   expression-result semantics. Base-typed updates dispatch through the generated polymorphic field
   contract. Numeric prefix/postfix updates preserve new/old results through the same storage paths.
6. Mutable static field compound assignments and numeric prefix/postfix updates must use the
   generated static storage contract. Compound assignment captures the getter result before the RHS
   and preserves assigned-value semantics; prefix/postfix forms preserve new/old results.
7. Copy-like numeric array-element compound and prefix/postfix updates plus `Array<String>` append
   assignment must update through the typed array storage contract. Compound assignment resolves
   the array, index, and current element before the RHS, evaluates each source expression once, and
   preserves the assigned-value result; prefix/postfix forms preserve new/old results.
8. Non-empty array literals must evaluate each source element once in order and coerce it through
   the literal's unified element type before storage. Nullable primitive elements use `Some(value)`
   for non-null sources and `None` for null; reusable reference values preserve Haxe aliasing rather
   than being moved away from subsequent source uses.
9. Static accessor properties must dispatch through their typed getter/setter methods for ordinary,
   compound, prefix/postfix, and String updates, preserving accessor calls and setter results.
10. Copy-like anonymous-object field compound updates must capture the object and current typed value
   before the RHS, end the read borrow before user code runs, and write through the existing typed
   anonymous get/set contract.
11. Anonymous records remain shared mutable reference values regardless of their field names. In
   particular, a `{ key, value }` record and a key-value iterator item must preserve alias-visible direct,
   compound, and prefix/postfix writes plus Haxe reference equality; the shape must not silently select
   owned Rust value semantics.
12. A mutable anonymous record with function-valued `hasNext` / `next` fields remains an ordinary shared
   record while satisfying Haxe's structural iterator protocol. Aliasing, function-field replacement,
   reference equality, manual calls, and `for` loops must agree with Haxe. Generated field reads must end
   their borrow before invoking the callback so callback-driven mutation of the same record is safe.
13. The nominal `haxe.iterators.ArrayIterator<T>` and `ArrayKeyValueIterator<T>` values exposed by inline
   array APIs must cross typed `Iterator<T>` / `KeyValueIterator<Int,T>` local, argument, and return
   boundaries without referencing upstream std modules absent from the generated crate. The source
   expression evaluates once; key/value iteration yields ordered integer indices plus ordinary shared
   `{key, value}` records. Reused bindings preserve one shared cursor, while proven last-use transfers
   remain clone-free. When that record representation erases a source generic from the Rust parameter
   type, the already-specialized Haxe call type supplies the explicit Rust type argument.
14. `haxe.DynamicAccess<T>.iterator()` and `keyValueIterator()` must preserve the upstream nominal
   iterator classes and cross typed `Iterator<T>` / `KeyValueIterator<String,T>` argument and return
   boundaries without eager value materialization. Construction evaluates the source once and snapshots
   its keys; each `next()` reads the current value for its captured key. Aliases share one cursor, key
   order remains unspecified, and the explicitly dynamic collection lookup returns immediately to `T`.
15. `haxe.iterators.StringIteratorUnicode` and `StringKeyValueIteratorUnicode` must iterate Unicode
   scalar code points rather than UTF-8 bytes or UTF-16 surrogate halves. Key/value keys are zero-based
   logical scalar positions. Nominal values must cross typed `Iterator<Int>` / `KeyValueIterator<Int,Int>`
   argument and return boundaries with one source evaluation and one alias-shared cursor. The Rust target
   must reuse its scalar-indexed string primitives rather than add a second runtime representation.
16. A value typed as a class that has subclasses must be usable wherever one of its ancestor classes
   is expected: as an argument, an array element, a local, a return value, a field, and as a nullable
   value, where null stays null. The value keeps its identity, its fields, and its overridden methods.
   On the Rust target, each such class is a trait object, and the class's trait takes its parent
   class's trait as a supertrait, so Rust converts the value without a runtime helper.
17. An override may return a narrower class than the method it overrides. A call through a value of
   the narrower type returns the narrower type, and a call through the wider type returns the wider
   type, from the same override. This holds when the narrower class has subclasses of its own, for
   chained calls, and for `super` calls to the overridden method.
18. A class with subclasses and an interface hold null wherever a class without subclasses does: in a
   field before its first assignment, a static, a local, an argument, a result, a container and generic
   code. Comparing with null gives the real answer, and using null throws an error that `catch` receives.
19. Reading an array outside its bounds, also with a negative index, does not end the program. A type
   that has null reads as null. `Int`, `Float`, `Bool` and `haxe.Int64` read as zero or false, as on
   other static targets, while the interpreter gives null. An enum value, a value struct or a type
   parameter has no such value in Rust, so the read throws an error that `catch` receives. `a[i] += v`
   and `a[i]++` past the end extend the array. A negative write index throws; Haxe leaves it open.
   Known gaps are listed in `haxe_rust-lorx`.

Conformance fixtures:

- `test/semantic_diff/abstract_class_methods`
- `test/semantic_diff/class_ancestor_upcast`
- `test/semantic_diff/null_polymorphic_values`
- `test/semantic_diff/null_polymorphic_boundaries`
- `test/semantic_diff/array_read_outside`
- `test/snapshot/array_read_outside_basic`
- `test/semantic_diff/covariant_override_polymorphic`
- `test/semantic_diff/generic_base_specialization`
- `test/semantic_diff/generic_interface_specialization`
- `test/semantic_diff/array_index_updates`
- `test/semantic_diff/array_string_element_append`
- `test/semantic_diff/nullable_array_literals`
- `test/semantic_diff/anonymous_key_value_aliasing`
- `test/semantic_diff/anonymous_iterator_aliasing`
- `test/semantic_diff/iterator_helper_boundary`
- `test/semantic_diff/array_key_value_iterator_boundary`
- `test/semantic_diff/dynamic_access_iterator_boundary`
- `test/semantic_diff/unicode_string_iterator_boundary`
- `test/semantic_diff/field_compound_rhs_mutation`
- `test/semantic_diff/polymorphic_field_updates`
- `test/semantic_diff/static_field_updates`
- `test/semantic_diff/static_property_updates`
- `test/semantic_diff/virtual_dispatch`

### 4) Sys environment semantics

1. `Sys.getEnv(missingKey)` must return `null`.

Conformance fixtures:

- `test/semantic_diff/sys_getenv_null`

### 5) Portable Option/Result idiom semantics

1. Portable Option/Result constructor semantics (`Some`/`None`, `Ok`/`Err`) must remain stable.
2. Portable combinator-style flows (`map`, `andThen`, `mapErr`, `orElse`, `unwrapOr`) must preserve
   reference behavior from `--interp` outputs.

Conformance fixtures:

- `test/semantic_diff/portable_option_result_basics`

## Contract invariance across lanes

If code stays on portable surfaces, semantics must remain equivalent with and without portable metal lanes (`@:rustMetal`, with `@:haxeMetal` accepted as a compatibility alias) for lane-clean modules.

Conformance fixtures:

- `test/semantic_diff_lanes/lane_clean_arithmetic`
- `test/semantic_diff_lanes/lane_clean_dispatch`

## Conformance gates

Portable semantics changes are valid only when these remain green:

```bash
python3 test/run-semantic-diff.py
python3 test/run-semantic-diff.py --suite lanes
bash test/run-snapshots.sh
```
