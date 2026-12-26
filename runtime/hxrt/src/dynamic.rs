use crate::untyped_array::{self, UntypedArray};
use std::any::Any;

use crate::array::Array;
use crate::cell::{HxCell, HxDynRef, HxRef};
use crate::exception;
use crate::hxref;

pub trait AnyClone: Any + Send + Sync {
    fn clone_box(&self) -> Box<dyn AnyClone>;
    fn as_any(&self) -> &dyn Any;
}

impl<T> AnyClone for T
where
    T: Any + Clone + Send + Sync + 'static,
{
    #[inline]
    fn clone_box(&self) -> Box<dyn AnyClone> {
        Box::new(self.clone())
    }

    #[inline]
    fn as_any(&self) -> &dyn Any {
        self
    }
}

impl Clone for Box<dyn AnyClone> {
    #[inline]
    fn clone(&self) -> Self {
        (**self).clone_box()
    }
}

/// Haxe-style dynamic value.
///
/// This is intentionally small but **semantics-focused**:
///
/// Why
/// - Many Haxe APIs accept `Dynamic` (e.g. `Sys.println`, thrown exception payloads).
/// - We need predictable, platform-style stringification (`Std.string`, `trace`, printing).
///
/// What
/// - Stores a boxed `Any` so the runtime can downcast to common primitives/containers.
/// - Provides a Haxe-style stringification method `to_haxe_string()`.
///
/// How
/// - `to_haxe_string()` handles common primitives and a few common `Option<T>` / `Array<T>` cases.
/// - Every other payload is formatted through the `PayloadOps` stored when the value was boxed. A class
///   instance boxed by `from_ref_with_type_id` calls its `toString` (see `HxToString`); a payload boxed
///   without a known Haxe text keeps a stable type-name marker (`<Dynamic:...>`), not a pointer address.
/// - The same `PayloadOps` reads and writes the fields of a class instance (`field_get`, `field_set`).
/// - Optional `type_id` metadata preserves Haxe class/enum RTTI across unavoidable `Dynamic` boundaries.
pub struct Dynamic(
    Option<Box<dyn AnyClone>>,
    &'static PayloadOps,
    usize,
    Option<u32>,
);

/// What a `Dynamic` can do with its payload that needs the payload's own type.
///
/// Why
/// - `Std.string`, `Sys.println`, and string concatenation of a `Dynamic` that holds a class instance
///   must call the instance's `toString`, and `d.field` / `d.field = v` must read and write its fields
///   (haxe_rust-6tyc). These are generated code. hxrt cannot name generated types, so it cannot
///   downcast to them.
///
/// What
/// - Six plain function pointers, chosen once at the boxing call where the payload type is still
///   known: `to_string`, `field_get` (`None` when the payload has no such field), `field_set`
///   (`Ok(true)` written, `Ok(false)` no such field, `Err(text)` the value does not fit the field),
///   `convert`, which gives a class instance as one of its supertypes (haxe_rust-j36d), `equals`,
///   which compares the payload with another one (haxe_rust-ltz5), and `enum_value`, which gives an enum
///   value as the trait that answers `Type.enumConstructor` and its siblings.
/// - `Dynamic` stores one `&'static PayloadOps`, so it is no larger than when it stored only the
///   formatter. There is no registry and no name lookup in hxrt: each class's own generated code
///   answers for its fields.
///
/// How
/// - `from_ref_with_type_id::<T>` stores `TypedOps::<T>::OPS`, which downcasts back to `T` and calls
///   `HxToString`. `from_value_with_type_id::<T>` stores `ValueOps::<T>::OPS`, which also compares with
///   `T`'s own `==`. Every other constructor stores `MarkerOps::<T>::OPS`, which prints the old marker
///   and has no fields.
/// - Only an enum value needs `equals`. `eq` compares numbers and strings by value and references by
///   pointer without it, so the other tables answer `false`.
pub struct PayloadOps {
    to_string: fn(&dyn Any) -> String,
    /// Whether `to_string` gives the Haxe text of the value, so no other check of its type is needed.
    has_text: bool,
    field_get: fn(&dyn Any, &str) -> Option<Dynamic>,
    field_set: fn(&dyn Any, &str, &Dynamic) -> Result<bool, String>,
    convert: fn(&dyn Any, &mut dyn Any) -> bool,
    equals: fn(&dyn Any, &dyn Any) -> bool,
    enum_value: fn(&dyn Any) -> Option<&dyn HxToString>,
    /// How to call a function value with untyped arguments, and how many parameters it has.
    call: Option<(CallFn, usize)>,
    /// The element access of an array whose element type the runtime does not know itself.
    array: Option<&'static dyn UntypedArray>,
}

/// Calls the function value that the payload holds. The compiler generates one for each signature.
pub type CallFn = fn(&dyn Any, &[Dynamic]) -> Dynamic;

impl PayloadOps {
    /// The operations of a boxed function value with `arity` parameters (haxe_rust-nzxk).
    ///
    /// Why
    /// - A `Dynamic` that holds a function can be called with other argument types than its own: an `Int`
    ///   for a `Float`, or fewer arguments. Only the compiler knows the signature, so it supplies `call`.
    pub const fn function(call: CallFn, arity: usize) -> PayloadOps {
        PayloadOps {
            to_string: function_text,
            has_text: true,
            field_get: no_field_get,
            field_set: no_field_set,
            convert: no_convert,
            equals: never_equal,
            enum_value: no_enum_value,
            call: Some((call, arity)),
            array: None,
        }
    }
}

impl PayloadOps {
    /// The operations of a boxed `Array<T>`.
    pub const fn array(elements: &'static dyn UntypedArray) -> PayloadOps {
        PayloadOps {
            to_string: null_to_string,
            has_text: false,
            field_get: no_field_get,
            field_set: no_field_set,
            convert: no_convert,
            equals: never_equal,
            enum_value: no_enum_value,
            call: None,
            array: Some(elements),
        }
    }
}

/// Haxe prints every function the same way.
const FUNCTION_TEXT: &str = "#fun";

fn function_text(_: &dyn Any) -> String {
    String::from(FUNCTION_TEXT)
}

/// Formatter for a payload boxed without a known Haxe text: the stable `<Dynamic:type>` marker.
fn marker_to_string<T: 'static>(_: &dyn Any) -> String {
    marker_of(std::any::type_name::<T>())
}

fn marker_of(type_name: &str) -> String {
    if type_name.contains("HxDynRef<dyn core::ops::function::Fn") {
        return String::from(FUNCTION_TEXT);
    }
    format!("<Dynamic:{type_name}>")
}

/// Formatter for `Dynamic::null()`. `to_haxe_string` answers `null` before it reads the formatter.
fn null_to_string(_: &dyn Any) -> String {
    String::from("null")
}

fn no_field_get(_: &dyn Any, _: &str) -> Option<Dynamic> {
    None
}

fn no_field_set(_: &dyn Any, _: &str, _: &Dynamic) -> Result<bool, String> {
    Ok(false)
}

fn no_convert(_: &dyn Any, _: &mut dyn Any) -> bool {
    false
}

fn no_enum_value(_: &dyn Any) -> Option<&dyn HxToString> {
    None
}

fn typed_enum_value<T: HxToString + 'static>(value: &dyn Any) -> Option<&dyn HxToString> {
    value.downcast_ref::<T>().map(|v| v as &dyn HxToString)
}

fn never_equal(_: &dyn Any, _: &dyn Any) -> bool {
    false
}

/// Two payloads of the same type `T` compare with `T`'s own `==`; a payload of another type differs.
fn value_equals<T: PartialEq + 'static>(a: &dyn Any, b: &dyn Any) -> bool {
    match (a.downcast_ref::<T>(), b.downcast_ref::<T>()) {
        (Some(x), Some(y)) => x == y,
        _ => false,
    }
}

fn typed_convert<T: HxToString + 'static>(value: &dyn Any, slot: &mut dyn Any) -> bool {
    value
        .downcast_ref::<T>()
        .is_some_and(|object| object.__hx_convert(slot))
}

/// Formatter for a payload whose type implements `HxToString`: downcast and call it.
fn typed_to_string<T: HxToString + 'static>(value: &dyn Any) -> String {
    match value.downcast_ref::<T>() {
        Some(v) => v.__hx_to_string(),
        None => marker_to_string::<T>(value),
    }
}

fn typed_field_get<T: HxToString + 'static>(value: &dyn Any, name: &str) -> Option<Dynamic> {
    value.downcast_ref::<T>()?.__hx_field_get(name)
}

fn typed_field_set<T: HxToString + 'static>(
    value: &dyn Any,
    name: &str,
    field_value: &Dynamic,
) -> Result<bool, String> {
    match value.downcast_ref::<T>() {
        Some(v) => v.__hx_field_set(name, field_value),
        None => Ok(false),
    }
}

static NULL_OPS: PayloadOps = PayloadOps {
    to_string: null_to_string,
    has_text: false,
    field_get: no_field_get,
    field_set: no_field_set,
    convert: no_convert,
    equals: never_equal,
    enum_value: no_enum_value,
    call: None,
    array: None,
};

/// The operations of a payload boxed without a known Haxe type.
struct MarkerOps<T>(std::marker::PhantomData<T>);

impl<T: 'static> MarkerOps<T> {
    const OPS: &'static PayloadOps = &PayloadOps {
        to_string: marker_to_string::<T>,
        has_text: false,
        field_get: no_field_get,
        field_set: no_field_set,
        convert: no_convert,
        equals: never_equal,
        enum_value: no_enum_value,
        call: None,
        array: None,
    };
}

/// The operations of a class instance (or another `HxToString` payload) boxed with its type.
struct TypedOps<T>(std::marker::PhantomData<T>);

impl<T: HxToString + 'static> TypedOps<T> {
    const OPS: &'static PayloadOps = &PayloadOps {
        to_string: typed_to_string::<T>,
        has_text: true,
        field_get: typed_field_get::<T>,
        field_set: typed_field_set::<T>,
        convert: typed_convert::<T>,
        equals: never_equal,
        enum_value: no_enum_value,
        call: None,
        array: None,
    };
}

/// The operations of an enum value: Haxe text, no fields, and equality by content.
struct ValueOps<T>(std::marker::PhantomData<T>);

impl<T: HxToString + PartialEq + 'static> ValueOps<T> {
    const OPS: &'static PayloadOps = &PayloadOps {
        to_string: typed_to_string::<T>,
        has_text: true,
        field_get: typed_field_get::<T>,
        field_set: typed_field_set::<T>,
        convert: typed_convert::<T>,
        equals: value_equals::<T>,
        enum_value: typed_enum_value::<T>,
        call: None,
        array: None,
    };
}

/// The operations of a boxed case of Haxe's `Option` enum (`from_option_case`).
struct OptionCaseOps<T>(std::marker::PhantomData<T>);

impl<T: HxToString + PartialEq + 'static> OptionCaseOps<T> {
    const OPS: &'static PayloadOps = &PayloadOps {
        to_string: option_case_to_string::<T>,
        has_text: true,
        field_get: no_field_get,
        field_set: no_field_set,
        convert: no_convert,
        equals: value_equals::<Option<T>>,
        enum_value: no_enum_value,
        call: None,
        array: None,
    };
}

fn option_case_to_string<T: HxToString + 'static>(value: &dyn Any) -> String {
    match value.downcast_ref::<Option<T>>() {
        Some(Some(held)) => format!("Some({})", held.__hx_to_string()),
        _ => String::from("None"),
    }
}

/// Haxe's string conversion (`Std.string`) of a typed value.
///
/// Why
/// - A `Dynamic` that holds a class instance must print what Haxe prints: the result of the object's
///   `toString`, or its class path when it has none. Only generated code knows the class.
///
/// What
/// - `__hx_to_string` returns the Haxe text of `self`. hxrt implements it for scalars, strings,
///   `Option<T>` (`None` is `null`), `Array<T>`, `Dynamic`, and the reference carriers of class
///   instances: `HxCell<T>`, `HxRef<T>` (null is `null`), `Arc<T>` (shared trait objects), and
///   `HxDynRef<T>` (nullable trait objects).
/// - Generated crates make every class trait and interface trait extend this trait, so a value typed as
///   a base class or an interface (`Arc<dyn BaseTrait>`) dispatches to the run-time class.
///
/// - `__hx_field_get` and `__hx_field_set` read and write a field of a class instance by its Haxe name,
///   for `d.field` on a `Dynamic` (haxe_rust-6tyc). Every other payload keeps the defaults: no fields.
///   The trait keeps its first name because generated crates name it.
///
/// How
/// - The method names have the `__hx_` prefix so they cannot collide with a Haxe method such as
///   `toString` (generated as `to_string`).
pub trait HxToString {
    fn __hx_to_string(&self) -> String;

    /// The value of the field named `name`, or `None` when there is no such field.
    fn __hx_field_get(&self, _name: &str) -> Option<Dynamic>
    where
        Self: 'static,
    {
        None
    }

    /// Stores `value` in the field named `name`: `Ok(true)` when written, `Ok(false)` when there is no
    /// such field, `Err(text)` when the value does not fit the field.
    fn __hx_field_set(&self, _name: &str, _value: &Dynamic) -> Result<bool, String> {
        Ok(false)
    }

    /// The Haxe name of an enum value's constructor. Generated code answers this and the next two only for
    /// enums, and only when the program asks for them (`Type.enumConstructor` and its siblings).
    fn __hx_enum_name(&self) -> Option<&'static str> {
        None
    }

    /// The position of an enum value's constructor in the enum.
    fn __hx_enum_index(&self) -> Option<i32> {
        None
    }

    /// The arguments of an enum value's constructor.
    fn __hx_enum_parameters(&self) -> Option<Vec<Dynamic>> {
        None
    }

    /// The object itself, for a call of a generic method through a parent class or an interface: only the
    /// running program knows its class (haxe_rust-1adt). A value that is no object keeps this default.
    fn __hx_any(&self) -> &dyn Any
    where
        Self: 'static,
    {
        &()
    }

    /// Stores this object in `slot`, an `Option` of a reference to one of its classes or interfaces.
    /// `false` when the object does not have the type that `slot` asks for (haxe_rust-j36d).
    fn __hx_convert(&self, _slot: &mut dyn Any) -> bool
    where
        Self: 'static,
    {
        false
    }
}

/// Implemented by generated code for each Haxe class that lives behind `HxRef<C>`.
///
/// Why
/// - Rust's orphan rule forbids a generated crate from implementing the hxrt trait `HxToString` for the
///   hxrt type `HxCell<C>`, even though `C` is local. A trait on the local type `C` itself is allowed.
///
/// What
/// - `__hx_to_string(this)` returns the Haxe text of the instance in `this`: its own or inherited
///   `toString`, or its dotted class path (`Plain`, `pack.Thing`, `_Main.Hidden`) when it has none.
///
/// - `__hx_field_get(this, name)` and `__hx_field_set(this, name, value)` read and write the instance
///   fields of the class by Haxe name (haxe_rust-6tyc). Generated code overrides them only for the field
///   names that the program reads or writes through `Dynamic`.
///
/// - `__hx_convert(this, slot)` fills `slot` when it is an `Option<HxRef<C>>` or `Option<HxRc<dyn T>>` of
///   the class itself or one of its supertypes, written with the class's own type parameters. Generated
///   code overrides it only for the types that the program converts a `Dynamic` to. `Self: 'static` is
///   what `Any` needs; it holds for every boxed value, so generic classes need no extra bound.
///
/// How
/// - hxrt turns this into `HxToString` for `HxCell<C>` and `HxRef<C>` with blanket impls. The methods
///   take the cell, the same receiver that generated instance methods take.
pub trait HxObject: Sized {
    fn __hx_to_string(this: &HxCell<Self>) -> String;

    /// The text of the object inside another value. A Haxe `toString` counts nesting from zero again.
    fn __hx_text(this: &HxCell<Self>) -> String {
        let _outer = Nesting::restart();
        Self::__hx_to_string(this)
    }

    fn __hx_field_get(_this: &HxCell<Self>, _name: &str) -> Option<Dynamic>
    where
        Self: 'static,
    {
        None
    }

    fn __hx_field_set(_this: &HxCell<Self>, _name: &str, _value: &Dynamic) -> Result<bool, String> {
        Ok(false)
    }

    fn __hx_convert(_this: &HxCell<Self>, _slot: &mut dyn Any) -> bool
    where
        Self: 'static,
    {
        false
    }
}

thread_local! {
    /// How many arrays, records and enum values enclose the value whose text is being built.
    static NESTING: std::cell::Cell<u32> = const { std::cell::Cell::new(0) };
}

/// Counts the values around the one that is being printed (haxe_rust-nw3h).
///
/// Why
/// - An array or record can contain itself. Without a limit its text overflows the stack, which ends the
///   process and which Haxe code cannot catch.
///
/// What
/// - Like Haxe, values inside six others print as `<...>`.
///
/// How
/// - A container calls `enter` before it prints its parts and `text` for each part. Dropping the value
///   restores the count, also when a part throws.
pub struct Nesting(u32);

impl Nesting {
    const LIMIT: u32 = 5;

    pub fn enter() -> Nesting {
        Nesting(NESTING.with(|depth| depth.replace(depth.get() + 1)))
    }

    /// Counts from zero until the result is dropped.
    fn restart() -> Nesting {
        Nesting(NESTING.with(|depth| depth.replace(0)))
    }

    pub fn text<T: HxToString + ?Sized>(&self, part: &T) -> String {
        if self.0 >= Self::LIMIT {
            return String::from("<...>");
        }
        part.__hx_to_string()
    }

    /// The text of a case of Haxe's `Option` enum, which metal stores as Rust's `Option`.
    pub fn option_text<T: HxToString>(&self, part: &Option<T>) -> String {
        match part {
            _ if self.0 >= Self::LIMIT => String::from("<...>"),
            Some(held) => format!("Some({})", Nesting::enter().text(held)),
            None => String::from("None"),
        }
    }

    /// `option_text` for a `Null<Option<T>>`, whose outer `Option` is Haxe's null.
    ///
    /// An enum that holds itself this way keeps the inner `Option` behind a shared pointer, so `C` is either.
    pub fn nullable_option_text<T, C>(&self, part: &Option<C>) -> String
    where
        T: HxToString,
        C: std::borrow::Borrow<Option<T>>,
    {
        match part {
            None if self.0 < Self::LIMIT => String::from("null"),
            None => String::from("<...>"),
            Some(case) => self.option_text(case.borrow()),
        }
    }
}

impl Drop for Nesting {
    fn drop(&mut self) {
        NESTING.with(|depth| depth.set(self.0));
    }
}

impl<T: HxObject> HxToString for HxCell<T> {
    #[inline]
    fn __hx_to_string(&self) -> String {
        T::__hx_text(self)
    }

    #[inline]
    fn __hx_any(&self) -> &dyn Any
    where
        Self: 'static,
    {
        self
    }

    #[inline]
    fn __hx_field_get(&self, name: &str) -> Option<Dynamic>
    where
        Self: 'static,
    {
        T::__hx_field_get(self, name)
    }

    #[inline]
    fn __hx_field_set(&self, name: &str, value: &Dynamic) -> Result<bool, String> {
        T::__hx_field_set(self, name, value)
    }

    fn __hx_convert(&self, slot: &mut dyn Any) -> bool
    where
        Self: 'static,
    {
        T::__hx_convert(self, slot)
    }
}

impl<T: HxObject> HxToString for HxRef<T> {
    fn __hx_to_string(&self) -> String {
        match self.as_arc_opt() {
            Some(cell) => T::__hx_text(cell),
            None => String::from("null"),
        }
    }

    fn __hx_field_get(&self, name: &str) -> Option<Dynamic>
    where
        Self: 'static,
    {
        T::__hx_field_get(self.as_arc_opt()?, name)
    }

    fn __hx_field_set(&self, name: &str, value: &Dynamic) -> Result<bool, String> {
        match self.as_arc_opt() {
            Some(cell) => T::__hx_field_set(cell, name, value),
            None => Ok(false),
        }
    }

    fn __hx_convert(&self, slot: &mut dyn Any) -> bool
    where
        Self: 'static,
    {
        self.as_arc_opt()
            .is_some_and(|cell| T::__hx_convert(cell, slot))
    }
}

impl<T: ?Sized + HxToString> HxToString for std::sync::Arc<T> {
    #[inline]
    fn __hx_to_string(&self) -> String {
        (**self).__hx_to_string()
    }

    #[inline]
    fn __hx_field_get(&self, name: &str) -> Option<Dynamic>
    where
        Self: 'static,
    {
        (**self).__hx_field_get(name)
    }

    #[inline]
    fn __hx_field_set(&self, name: &str, value: &Dynamic) -> Result<bool, String> {
        (**self).__hx_field_set(name, value)
    }

    fn __hx_convert(&self, slot: &mut dyn Any) -> bool
    where
        Self: 'static,
    {
        (**self).__hx_convert(slot)
    }
}

/// A boxed value prints as the value inside (a recursive enum argument declared as `Box<E>`).
impl<T: ?Sized + HxToString> HxToString for Box<T> {
    #[inline]
    fn __hx_to_string(&self) -> String {
        (**self).__hx_to_string()
    }
}

impl<T: ?Sized + HxToString> HxToString for HxDynRef<T> {
    fn __hx_to_string(&self) -> String {
        match self.as_arc_opt() {
            Some(value) => value.__hx_to_string(),
            None => String::from("null"),
        }
    }

    fn __hx_field_get(&self, name: &str) -> Option<Dynamic>
    where
        Self: 'static,
    {
        self.as_arc_opt()?.__hx_field_get(name)
    }

    fn __hx_field_set(&self, name: &str, value: &Dynamic) -> Result<bool, String> {
        match self.as_arc_opt() {
            Some(value_ref) => value_ref.__hx_field_set(name, value),
            None => Ok(false),
        }
    }

    fn __hx_convert(&self, slot: &mut dyn Any) -> bool
    where
        Self: 'static,
    {
        self.as_arc_opt()
            .is_some_and(|object| (**object).__hx_convert(slot))
    }
}

impl<T: HxToString> HxToString for Option<T> {
    fn __hx_to_string(&self) -> String {
        match self {
            Some(value) => value.__hx_to_string(),
            None => String::from("null"),
        }
    }
}

/// `[a,b]`, as Haxe prints arrays. The elements are copied out first, so an element's `toString` runs
/// without the array's lock held (it may read or change the same array).
impl<T: HxToString + Clone> HxToString for Array<T> {
    fn __hx_to_string(&self) -> String {
        if self.is_null() {
            return String::from("null");
        }
        let nesting = Nesting::enter();
        let parts: Vec<String> = self
            .to_vec()
            .iter()
            .map(|item| nesting.text(item))
            .collect();
        format!("[{}]", parts.join(","))
    }
}

impl HxToString for Dynamic {
    #[inline]
    fn __hx_to_string(&self) -> String {
        self.to_haxe_string()
    }
}

impl HxToString for crate::string::HxString {
    #[inline]
    fn __hx_to_string(&self) -> String {
        self.to_haxe_string()
    }
}

/// Scalars and native strings print like `to_haxe_string` prints them inside a `Dynamic`.
macro_rules! display_to_haxe_string {
    ($($t:ty),*) => {$(
        impl HxToString for $t {
            #[inline]
            fn __hx_to_string(&self) -> String {
                self.to_string()
            }
        }
    )*};
}
display_to_haxe_string!(i32, i64, f64, bool, String);

/// `{a: 1, b: x}`, as Haxe prints an anonymous or dynamic object. Callers pass entries they have
/// already copied out of the object, so a field's `toString` runs without the object's lock held.
pub(crate) fn object_fields_to_haxe_string(entries: Vec<(String, Dynamic)>) -> String {
    let nesting = Nesting::enter();
    let parts: Vec<String> = entries
        .iter()
        .map(|(key, value)| format!("{}: {}", key, nesting.text(value)))
        .collect();
    format!("{{{}}}", parts.join(", "))
}

impl Clone for Dynamic {
    #[inline]
    fn clone(&self) -> Self {
        Dynamic(self.0.clone(), self.1, self.2, self.3)
    }
}

impl Default for Dynamic {
    #[inline]
    fn default() -> Self {
        Dynamic::null()
    }
}

impl Dynamic {
    #[inline]
    pub fn null() -> Dynamic {
        Dynamic(None, &NULL_OPS, 0, None)
    }

    #[inline]
    pub fn is_null(&self) -> bool {
        self.0.is_none()
    }

    #[inline]
    pub fn from<T>(value: T) -> Dynamic
    where
        T: Any + Clone + Send + Sync + 'static,
    {
        Dynamic(Some(Box::new(value)), MarkerOps::<T>::OPS, 0, None)
    }

    /// Box a Haxe reference (class, interface, array, anonymous record or function value).
    ///
    /// A null reference becomes the `Dynamic` null, as in Haxe: `var d:Dynamic = (null:C)` makes
    /// `d == null` true and prints `null` (haxe_rust-gs1p).
    #[inline]
    pub fn from_ref<T>(value: T) -> Dynamic
    where
        T: hxref::HxRefLike + Any + Clone + Send + Sync + 'static,
    {
        let ptr = value.ptr_usize();
        if ptr == 0 {
            return Dynamic::null();
        }
        // A record that is a view of an object is that object. Rust resolves the test for each type.
        if let Some(record) = (&value as &dyn Any).downcast_ref::<HxRef<crate::anon::Anon>>() {
            // The caller must not hold the record's write lock: generated code converts a value first.
            if let Some(object) = record.borrow_again().viewed() {
                return object.clone();
            }
        }
        Dynamic(Some(Box::new(value)), MarkerOps::<T>::OPS, ptr, None)
    }

    /// Box a Haxe reference that prints its Haxe text, such as an array of arrays.
    ///
    /// `to_haxe_string` knows arrays of numbers, booleans and strings by their type. For any other element
    /// type the compiler calls this function, so `[[1,2],[3]]` prints as Haxe prints it and not as the
    /// marker of its Rust type (haxe_rust-p906.2).
    #[inline]
    pub fn from_ref_with_text<T>(value: T) -> Dynamic
    where
        T: HxToString + hxref::HxRefLike + Any + Clone + Send + Sync + 'static,
    {
        let ptr = value.ptr_usize();
        if ptr == 0 {
            return Dynamic::null();
        }
        Dynamic(Some(Box::new(value)), TypedOps::<T>::OPS, ptr, None)
    }

    /// Value-style `Dynamic` boxing with type id metadata and Haxe text.
    ///
    /// Why
    /// - An enum value boxed into Dynamic (`"c=" + Rgb(1, 2, 3)`, `Std.string(Red)`) must print its
    ///   constructor, as Haxe does, not the Rust marker (haxe_rust-a5e5).
    ///
    /// What
    /// - Equivalent to `from_with_type_id(...)`, with a typed formatter and typed equality, so two
    ///   Dynamics holding the same constructor are equal (haxe_rust-ltz5). Generated code calls it for a
    ///   value whose type implements `HxToString` (each generated enum).
    #[inline]
    pub fn from_value_with_type_id<T>(value: T, type_id: u32) -> Dynamic
    where
        T: HxToString + PartialEq + Any + Clone + Send + Sync + 'static,
    {
        Dynamic(Some(Box::new(value)), ValueOps::<T>::OPS, 0, Some(type_id))
    }

    /// Box a value into `Dynamic` while attaching a stable target-level type id.
    ///
    /// Why
    /// - `Std.isOfType(value:Dynamic, SomeClass)` needs runtime type checks for class/enum values.
    /// - A plain Rust `Any` downcast is not enough for subtype checks.
    ///
    /// What
    /// - Stores the same payload as `from(...)`, plus `Some(type_id)`.
    ///
    /// How
    /// - The compiler computes stable ids and passes them at the dynamic boundary.
    #[inline]
    pub fn from_with_type_id<T>(value: T, type_id: u32) -> Dynamic
    where
        T: Any + Clone + Send + Sync + 'static,
    {
        Dynamic(Some(Box::new(value)), MarkerOps::<T>::OPS, 0, Some(type_id))
    }

    /// Reference-style `Dynamic` boxing variant with attached stable type id metadata.
    ///
    /// Why
    /// - Class instances are represented as shared references (`HxRef` / `HxRc`) and must retain:
    ///   - pointer identity (for `Dynamic` equality semantics),
    ///   - runtime type id (for `Std.isOfType` subtype checks through `Dynamic`).
    /// - Haxe prints a class instance with its `toString` (or its class path), which only the
    ///   instance's type knows, so this is also where its formatter is chosen.
    ///
    /// What
    /// - Equivalent to `from_ref(...)`, with `Some(type_id)` metadata and a typed formatter.
    ///
    /// How
    /// - Stores pointer identity via `HxRefLike::ptr_usize()`; a null reference becomes the `Dynamic`
    ///   null, as in `from_ref` (haxe_rust-gs1p).
    /// - Stores compiler-provided type id metadata in the dynamic header.
    /// - Stores `TypedOps::<T>::OPS`, which formats the instance and reads and writes its fields. Generated
    ///   code makes `T: HxToString` hold for every class reference it passes here (`HxRef<C>`,
    ///   `Arc<dyn BaseTrait>`, `HxDynRef<dyn Iface>`).
    #[inline]
    pub fn from_ref_with_type_id<T>(value: T, type_id: u32) -> Dynamic
    where
        T: HxToString + hxref::HxRefLike + Any + Clone + Send + Sync + 'static,
    {
        let ptr = value.ptr_usize();
        if ptr == 0 {
            return Dynamic::null();
        }
        Dynamic(
            Some(Box::new(value)),
            TypedOps::<T>::OPS,
            ptr,
            Some(type_id),
        )
    }

    /// Pointer identity for Haxe reference-like values boxed into `Dynamic`.
    ///
    /// This is `0` for:
    /// - `null`
    /// - non-reference values boxed via `Dynamic::from`
    #[inline]
    pub fn ptr_usize(&self) -> usize {
        self.2
    }

    /// Return optional stable runtime type-id metadata carried across dynamic boundaries.
    ///
    /// Why
    /// - `Std.isOfType` on `Dynamic` class/enum values needs backend-stable ids at runtime.
    ///
    /// What
    /// - `Some(id)` when the compiler boxed the value through `*_with_type_id`.
    /// - `None` for payloads that do not carry class/enum RTTI metadata.
    #[inline]
    pub fn type_id(&self) -> Option<u32> {
        self.3
    }

    pub fn to_haxe_string(&self) -> String {
        let Some(payload) = self.0.as_ref() else {
            return String::from("null");
        };

        // A class instance or an enum value prints itself. `Some(1)` of Haxe's `Option` has the Rust type of a
        // `Null<Int>`, so the checks below would take it for one.
        if self.1.has_text {
            return (self.1.to_string)(payload.as_ref().as_any());
        }

        if let Some(v) = self.downcast_ref::<crate::string::HxString>() {
            return v.to_haxe_string();
        }
        if let Some(v) = self.downcast_ref::<String>() {
            return v.clone();
        }
        if let Some(v) = self.downcast_ref::<i32>() {
            return v.to_string();
        }
        if let Some(v) = self.downcast_ref::<f64>() {
            return v.to_string();
        }
        if let Some(v) = self.downcast_ref::<i64>() {
            return v.to_string();
        }
        if let Some(v) = self.downcast_ref::<bool>() {
            return v.to_string();
        }

        // Common `Null<T>` representations (lowered to `Option<T>`).
        if let Some(v) = self.downcast_ref::<Option<i32>>() {
            return match v {
                Some(x) => x.to_string(),
                None => String::from("null"),
            };
        }
        if let Some(v) = self.downcast_ref::<Option<f64>>() {
            return match v {
                Some(x) => x.to_string(),
                None => String::from("null"),
            };
        }
        if let Some(v) = self.downcast_ref::<Option<bool>>() {
            return match v {
                Some(x) => x.to_string(),
                None => String::from("null"),
            };
        }
        if let Some(v) = self.downcast_ref::<Option<String>>() {
            return match v {
                Some(x) => x.clone(),
                None => String::from("null"),
            };
        }

        // Common `Array<T>` instantiations (kept concrete so we can downcast).
        if let Some(v) = self.downcast_ref::<crate::array::Array<i32>>() {
            return v.__hx_to_string();
        }
        if let Some(v) = self.downcast_ref::<crate::array::Array<f64>>() {
            return v.__hx_to_string();
        }
        if let Some(v) = self.downcast_ref::<crate::array::Array<bool>>() {
            return v.__hx_to_string();
        }
        if let Some(v) = self.downcast_ref::<crate::array::Array<String>>() {
            return v.__hx_to_string();
        }
        if let Some(v) = self.downcast_ref::<crate::array::Array<crate::string::HxString>>() {
            return v.__hx_to_string();
        }

        if let Some(v) = self.downcast_ref::<crate::io::Error>() {
            return v.to_haxe_string();
        }

        // Containers that reach `Dynamic` through untyped boxing (`Array<Dynamic>` literals,
        // object literals, `Json.parse`, `sys.db` rows). Their elements are `Dynamic` themselves.
        if let Some(v) = self.downcast_ref::<crate::array::Array<Dynamic>>() {
            return v.__hx_to_string();
        }
        // A native `haxe.Int64` array or nullable value boxed as Dynamic (haxe_rust-88cu).
        if let Some(v) = self.downcast_ref::<crate::array::Array<i64>>() {
            return v.__hx_to_string();
        }
        if let Some(v) = self.downcast_ref::<Option<i64>>() {
            return v.__hx_to_string();
        }
        if let Some(v) = self.downcast_ref::<HxRef<crate::anon::Anon>>() {
            return v.__hx_to_string();
        }

        match (self.0.as_ref(), self.1.array) {
            (Some(payload), Some(elements)) => {
                untyped_array::text(elements, payload.as_ref().as_any())
            }
            (Some(payload), None) => (self.1.to_string)(payload.as_ref().as_any()),
            (None, _) => String::from("null"),
        }
    }

    /// The array in this value with its element access.
    pub(crate) fn as_array(&self) -> Option<(&dyn Any, &'static dyn UntypedArray)> {
        let array = self.0.as_ref()?.as_ref().as_any();
        let elements = match self.1.array {
            Some(elements) => elements,
            None => untyped_array::basic(array)?,
        };
        Some((array, elements))
    }

    /// The elements of the array in this value.
    pub(crate) fn array_values(&self) -> Vec<Dynamic> {
        let Some((array, elements)) = self.as_array() else {
            throw_text(format!("{} is not an array", self.to_haxe_string()));
        };
        untyped_array::values(elements, array)
    }

    /// Boxes another array of the same element type as the one in this value.
    pub(crate) fn with_array<T: Clone + Send + Sync + 'static>(
        &self,
        array: crate::array::Array<T>,
    ) -> Dynamic {
        let ptr = hxref::HxRefLike::ptr_usize(&array);
        Dynamic(Some(Box::new(array)), self.1, ptr, None)
    }

    /// The class instance in this value as a reference of type `T`, one of its classes or interfaces, when
    /// it was boxed as another one. The object fills the slot itself, because only its generated code
    /// knows its supertypes (haxe_rust-j36d).
    pub(crate) fn converted_object<T: Any>(&self) -> Option<T> {
        let mut slot: Option<T> = None;
        if let Some(payload) = self.0.as_ref() {
            (self.1.convert)(payload.as_ref().as_any(), &mut slot);
        }
        slot
    }

    /// Whether this holds an object of a generated class: the only references boxed with a type id.
    pub(crate) fn is_class_instance(&self) -> bool {
        self.2 != 0 && self.3.is_some()
    }

    /// Whether this holds a string or an array, which have fields such as `length` but are not records.
    pub(crate) fn is_text_or_array(&self) -> bool {
        is_text(self) || is_array(self)
    }

    #[inline]
    pub fn downcast_ref<T: Any + 'static>(&self) -> Option<&T> {
        let any = self.0.as_ref()?.as_ref().as_any();
        any.downcast_ref::<T>()
    }

    #[inline]
    pub fn downcast<T: Any + Clone + 'static>(self) -> Result<Box<T>, Dynamic> {
        match self.0 {
            None => Err(self),
            Some(b) => {
                let any = b.as_ref().as_any();
                if let Some(v) = any.downcast_ref::<T>() {
                    Ok(Box::new(v.clone()))
                } else {
                    Err(Dynamic(Some(b), self.1, self.2, self.3))
                }
            }
        }
    }
}

impl hxref::HxRefLike for Dynamic {
    fn ptr_usize(&self) -> usize {
        self.2
    }
}

impl std::fmt::Debug for Dynamic {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.to_haxe_string())
    }
}

impl std::fmt::Display for Dynamic {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.to_haxe_string())
    }
}

#[inline]
pub fn from<T>(value: T) -> Dynamic
where
    T: Any + Clone + Send + Sync + 'static,
{
    Dynamic::from(value)
}

#[inline]
pub fn from_ref<T>(value: T) -> Dynamic
where
    T: hxref::HxRefLike + Any + Clone + Send + Sync + 'static,
{
    Dynamic::from_ref(value)
}

#[inline]
pub fn from_ref_with_text<T>(value: T) -> Dynamic
where
    T: HxToString + hxref::HxRefLike + Any + Clone + Send + Sync + 'static,
{
    Dynamic::from_ref_with_text(value)
}

#[inline]
pub fn from_with_type_id<T>(value: T, type_id: u32) -> Dynamic
where
    T: Any + Clone + Send + Sync + 'static,
{
    Dynamic::from_with_type_id(value, type_id)
}

#[inline]
pub fn from_ref_with_type_id<T>(value: T, type_id: u32) -> Dynamic
where
    T: HxToString + hxref::HxRefLike + Any + Clone + Send + Sync + 'static,
{
    Dynamic::from_ref_with_type_id(value, type_id)
}

#[inline]
pub fn from_value_with_type_id<T>(value: T, type_id: u32) -> Dynamic
where
    T: HxToString + PartialEq + Any + Clone + Send + Sync + 'static,
{
    Dynamic::from_value_with_type_id(value, type_id)
}

/// Boxes a value of Haxe's `Option` enum, which metal stores as Rust's `Option`.
///
/// Why
/// - The same Rust type also stands for `Null<T>`, whose text is the value itself or `null`. Once the value
///   is a `Dynamic`, only its box can tell that `Some(1)` and `None` are meant (haxe_rust-8gx3).
#[inline]
pub fn from_option_case<T>(value: Option<T>, type_id: u32) -> Dynamic
where
    T: HxToString + PartialEq + Any + Clone + Send + Sync + 'static,
{
    Dynamic(
        Some(Box::new(value)),
        OptionCaseOps::<T>::OPS,
        0,
        Some(type_id),
    )
}

/// The text a `Dynamic` holding a value of type `T` prints when `T` has no Haxe text: the Rust
/// marker. Generated enums print such a constructor argument (a function, for example) with it
/// (haxe_rust-a5e5).
pub fn marker_text<T: ?Sized>(_: &T) -> String {
    marker_of(std::any::type_name::<T>())
}

/// Boxes a function value that can be called through the `Dynamic`: `ops` comes from `PayloadOps::function`.
pub fn from_function<F>(value: crate::cell::HxDynRef<F>, ops: &'static PayloadOps) -> Dynamic
where
    F: ?Sized + Send + Sync + 'static,
{
    let ptr = hxref::HxRefLike::ptr_usize(&value);
    if ptr == 0 {
        return Dynamic::null();
    }
    Dynamic(Some(Box::new(value)), ops, ptr, None)
}

/// The function value inside a payload, for a generated `CallFn`.
pub fn function_of<F: 'static>(payload: &dyn Any) -> &F {
    payload
        .downcast_ref::<F>()
        .expect("a call table belongs to its own signature")
}

/// Argument `index` of an untyped call. An argument that the caller left out is null.
pub fn call_argument(arguments: &[Dynamic], index: usize) -> Dynamic {
    arguments.get(index).cloned().unwrap_or_else(Dynamic::null)
}

/// `function(arguments...)` where only the running program knows what `function` holds.
pub fn call(function: &Dynamic, arguments: Vec<Dynamic>) -> Dynamic {
    let (Some(payload), Some((call, arity))) = (
        function.0.as_ref().map(|held| held.as_ref().as_any()),
        function.1.call,
    ) else {
        throw_text(format!("Cannot call {}", function.to_haxe_string()));
    };
    if arguments.len() > arity {
        throw_text(format!(
            "Too many arguments: {} given, {arity} expected",
            arguments.len()
        ));
    }
    call(payload, &arguments)
}

/// Whether the value is a function (`Reflect.isFunction`).
pub fn is_function(value: &Dynamic) -> bool {
    value.1.call.is_some()
}

/// The answer of a generated class to the reserved field name `@fields`.
pub fn name_list(names: Vec<&str>) -> Dynamic {
    Dynamic::from_ref(crate::array::Array::from_vec(
        names
            .into_iter()
            .map(crate::string::HxString::from)
            .collect::<Vec<crate::string::HxString>>(),
    ))
}

/// The answer of `haxe.ds.StringMap` to the reserved field name `@record`: a record with the map's entries.
pub fn record_of<'a, K: AsRef<str> + 'a, V: Clone + 'a>(
    entries: impl Iterator<Item = (&'a K, &'a V)>,
    boxed: impl Fn(V) -> Dynamic,
) -> Dynamic {
    let record = crate::cell::HxRef::new(crate::anon::Anon::untyped());
    for (key, value) in entries {
        crate::anon::anon_set(&record, key.as_ref(), boxed(value.clone()));
    }
    Dynamic::from_ref(record)
}

/// What `haxe.Json.stringify` writes for a class instance (a record of its fields) or an enum value (the
/// index of its constructor), or `None` for other values.
#[cfg(feature = "json")]
pub(crate) fn json_form(value: &Dynamic) -> Option<Dynamic> {
    let payload = value.0.as_ref()?.as_ref().as_any();
    if let Some(index) = (value.1.enum_value)(payload).and_then(|v| v.__hx_enum_index()) {
        return Some(Dynamic::from(index));
    }
    if let Some(record) = (value.1.field_get)(payload, "@record") {
        return Some(record);
    }
    let names = (value.1.field_get)(payload, "@fields")?;
    let record = crate::cell::HxRef::new(crate::anon::Anon::untyped());
    for name in names
        .downcast_ref::<crate::array::Array<crate::string::HxString>>()?
        .to_vec()
    {
        let name = name.as_deref()?;
        let field = field_get(value, name);
        if !is_function(&field) {
            crate::anon::anon_set(&record, name, field);
        }
    }
    Some(Dynamic::from_ref(record))
}

/// `Reflect.getProperty(object, name)`: calls the getter when the class has one.
pub fn property_get(object: &Dynamic, name: &str) -> Dynamic {
    let getter = field_get(object, &format!("get_{name}"));
    if is_function(&getter) {
        return call(&getter, Vec::new());
    }
    field_get(object, name)
}

/// `Reflect.setProperty(object, name, value)`: calls the setter when the class has one.
pub fn property_set(object: &Dynamic, name: &str, value: Dynamic) {
    let setter = field_get(object, &format!("set_{name}"));
    if is_function(&setter) {
        call(&setter, vec![value]);
        return;
    }
    field_set(object, name, value);
}

/// Whether the value is an object (`Reflect.isObject`): a record, a class instance, an array, a String, or
/// a class or enum itself.
pub fn is_object(value: &Dynamic) -> bool {
    !(value.is_null()
        || is_function(value)
        || is_enum_value(value)
        || value.downcast_ref::<i32>().is_some()
        || value.downcast_ref::<f64>().is_some()
        || value.downcast_ref::<bool>().is_some())
}

/// Whether two untyped values hold the same function (`Reflect.compareMethods`).
pub fn same_function(first: &Dynamic, second: &Dynamic) -> bool {
    is_function(first) && is_function(second) && first.ptr_usize() == second.ptr_usize()
}

type VarArgsFunction = dyn Fn(crate::array::Array<Dynamic>) -> Dynamic + Send + Sync;
type VarArgsProcedure = dyn Fn(crate::array::Array<Dynamic>) + Send + Sync;

/// A function that gets all its arguments in one array. The wrapper keeps a read as a typed function from
/// finding the inner one, which would take the array itself for the argument.
struct VarArgs<F: ?Sized>(crate::cell::HxDynRef<F>);

impl<F: ?Sized> Clone for VarArgs<F> {
    fn clone(&self) -> Self {
        VarArgs(self.0.clone())
    }
}

static VAR_ARGS_FUNCTION: PayloadOps = PayloadOps::function(
    |payload, arguments| {
        let function = function_of::<VarArgs<VarArgsFunction>>(payload);
        (function.0)(crate::array::Array::from_vec(arguments.to_vec()))
    },
    usize::MAX,
);

static VAR_ARGS_PROCEDURE: PayloadOps = PayloadOps::function(
    |payload, arguments| {
        let function = function_of::<VarArgs<VarArgsProcedure>>(payload);
        (function.0)(crate::array::Array::from_vec(arguments.to_vec()));
        Dynamic::null()
    },
    usize::MAX,
);

/// `Reflect.makeVarArgs(function)`.
pub fn var_args_function(function: crate::cell::HxDynRef<VarArgsFunction>) -> Dynamic {
    let ptr = hxref::HxRefLike::ptr_usize(&function);
    Dynamic(
        Some(Box::new(VarArgs(function))),
        &VAR_ARGS_FUNCTION,
        ptr,
        None,
    )
}

/// `Reflect.makeVarArgs(function)` for a function without a result.
pub fn var_args_procedure(function: crate::cell::HxDynRef<VarArgsProcedure>) -> Dynamic {
    let ptr = hxref::HxRefLike::ptr_usize(&function);
    Dynamic(
        Some(Box::new(VarArgs(function))),
        &VAR_ARGS_PROCEDURE,
        ptr,
        None,
    )
}

#[inline]
fn map_string_array<S>(values: Array<String>) -> Array<S>
where
    S: From<String> + Clone,
{
    Array::from_vec(values.to_vec().into_iter().map(S::from).collect())
}

/// Return field names for a `Dynamic` receiver when it is a dynamic object.
///
/// Semantics:
/// - If `obj` is a boxed `HxRef<anon::Anon>`: returns its keys.
/// - Otherwise: returns an empty array.
#[inline]
pub fn field_names<S>(obj: &Dynamic) -> Array<S>
where
    S: From<String> + Clone,
{
    if let Some(a) = obj.downcast_ref::<crate::cell::HxRef<crate::anon::Anon>>() {
        return map_string_array(crate::anon::anon_keys(a));
    }
    Array::<S>::new()
}

/// Read a dynamic field from a `Dynamic` receiver.
///
/// Semantics:
/// - If `obj` is an anonymous object: returns the field value or `null` if
///   missing.
/// - If `obj` holds a class instance: returns the instance field, read by the class's own generated
///   code (haxe_rust-6tyc). Like the Haxe interpreter, this reads the stored value without calling a
///   property getter.
/// - `length` of a string or array.
/// - Otherwise: returns `null`.
#[inline]
pub fn field_get(obj: &Dynamic, key: &str) -> Dynamic {
    if let Some(a) = obj.downcast_ref::<crate::cell::HxRef<crate::anon::Anon>>() {
        return crate::anon::anon_get(a, key);
    }
    object_field(obj, key).unwrap_or_else(Dynamic::null)
}

/// The text of a `Dynamic` that holds a Haxe `String`: a native `String` (metal, `Json.parse`) or a
/// non-null `HxString` (portable). `None` for any other payload, including null.
pub fn as_str(value: &Dynamic) -> Option<&str> {
    if let Some(s) = value.downcast_ref::<String>() {
        return Some(s.as_str());
    }
    if let Some(s) = value.downcast_ref::<crate::string::HxString>() {
        return s.as_deref();
    }
    None
}

/// Whether the value is a `String`.
pub fn is_text(value: &Dynamic) -> bool {
    as_str(value).is_some()
}

/// Whether the value is an array, of any element type.
pub fn is_array(value: &Dynamic) -> bool {
    value.as_array().is_some()
}

/// Whether the value is a `haxe.io.Bytes`.
pub fn is_bytes(value: &Dynamic) -> bool {
    value.downcast_ref::<HxRef<crate::bytes::Bytes>>().is_some()
}

/// The length of an array held in `Dynamic`.
fn array_len(value: &Dynamic) -> Option<i32> {
    let (array, elements) = value.as_array()?;
    Some(elements.len(array) as i32)
}

/// Calls a Haxe `String` instance method on the text of a `Dynamic` string receiver.
///
/// Why
/// - `d.toUpperCase()` on a `Dynamic` that holds a string (for example a `Json.parse` field) is decided
///   at run time: the compiler knows the method name but not the payload. Without this, the generic
///   dynamic call found no function and threw `Null Access`.
///
/// What
/// - Implements `toUpperCase`, `toLowerCase`, `toString`, `charAt`, `charCodeAt`, `indexOf`,
///   `lastIndexOf`, `split`, `substr`, and `substring` with the same semantics as the typed lowering.
///   String results are boxed as `S`, the profile's string type, and `split` boxes `Array<S>`, so a
///   later typed cast finds the profile's representation. `charCodeAt` out of range gives `null`.
/// - An `Int` argument accepts `Int` or `Float` (truncated); an optional argument that is missing or
///   `null` counts as omitted. A wrong argument type, a wrong count, or an unknown name throws a
///   catchable Haxe string.
///
/// How
/// - The compiler calls this only for those ten method names, after it has checked with `as_str` that
///   the receiver holds a string; every other receiver keeps the ordinary dynamic call.
pub fn call_string_method<S>(s: &str, name: &str, args: &[Dynamic]) -> Dynamic
where
    S: From<String> + Clone + Send + Sync + 'static,
{
    fn fail<S: From<String> + Clone + Send + Sync + 'static>(message: String) -> ! {
        crate::exception::throw(Dynamic::from(S::from(message)))
    }
    fn arity<S: From<String> + Clone + Send + Sync + 'static>(
        name: &str,
        args: &[Dynamic],
        min: usize,
        max: usize,
    ) {
        if args.len() < min || args.len() > max {
            fail::<S>(format!(
                "String.{} expects {} to {} arguments, got {}",
                name,
                min,
                max,
                args.len()
            ));
        }
    }
    fn int_arg<S: From<String> + Clone + Send + Sync + 'static>(
        name: &str,
        args: &[Dynamic],
        index: usize,
    ) -> Option<i32> {
        let value = args.get(index)?;
        if value.is_null() {
            return None;
        }
        if let Some(v) = value.downcast_ref::<i32>() {
            return Some(*v);
        }
        if let Some(v) = value.downcast_ref::<Option<i32>>() {
            return *v;
        }
        if let Some(v) = value.downcast_ref::<f64>() {
            return Some(v.trunc() as i32);
        }
        fail::<S>(format!(
            "String.{}: argument {} must be an Int",
            name,
            index + 1
        ))
    }
    fn required_int<S: From<String> + Clone + Send + Sync + 'static>(
        name: &str,
        args: &[Dynamic],
        index: usize,
    ) -> i32 {
        match int_arg::<S>(name, args, index) {
            Some(v) => v,
            None => fail::<S>(format!(
                "String.{}: argument {} must be an Int",
                name,
                index + 1
            )),
        }
    }
    fn str_arg<S: From<String> + Clone + Send + Sync + 'static>(
        name: &str,
        args: &[Dynamic],
        index: usize,
    ) -> String {
        match args.get(index).and_then(as_str) {
            Some(v) => v.to_string(),
            None => fail::<S>(format!(
                "String.{}: argument {} must be a String",
                name,
                index + 1
            )),
        }
    }
    let text = |value: String| Dynamic::from(S::from(value));
    match name {
        "toUpperCase" => {
            arity::<S>(name, args, 0, 0);
            text(s.to_uppercase())
        }
        "toLowerCase" => {
            arity::<S>(name, args, 0, 0);
            text(crate::string::to_lower_case(s))
        }
        "toString" => {
            arity::<S>(name, args, 0, 0);
            text(s.to_string())
        }
        "charAt" => {
            arity::<S>(name, args, 1, 1);
            text(crate::string::char_at(s, required_int::<S>(name, args, 0)))
        }
        "charCodeAt" => {
            arity::<S>(name, args, 1, 1);
            match crate::string::char_code_at(s, required_int::<S>(name, args, 0)) {
                Some(code) => Dynamic::from(code),
                None => Dynamic::null(),
            }
        }
        "indexOf" => {
            arity::<S>(name, args, 1, 2);
            let sub = str_arg::<S>(name, args, 0);
            Dynamic::from(crate::string::index_of(
                s,
                &sub,
                int_arg::<S>(name, args, 1),
            ))
        }
        "lastIndexOf" => {
            arity::<S>(name, args, 1, 2);
            let sub = str_arg::<S>(name, args, 0);
            Dynamic::from(crate::string::last_index_of(
                s,
                &sub,
                int_arg::<S>(name, args, 1),
            ))
        }
        "split" => {
            arity::<S>(name, args, 1, 1);
            let delim = str_arg::<S>(name, args, 0);
            let parts: Vec<S> = crate::string::split(s, &delim)
                .to_vec()
                .into_iter()
                .map(S::from)
                .collect();
            Dynamic::from_ref(crate::array::Array::<S>::from_vec(parts))
        }
        "substr" => {
            arity::<S>(name, args, 1, 2);
            text(crate::string::substr(
                s,
                required_int::<S>(name, args, 0),
                int_arg::<S>(name, args, 1),
            ))
        }
        "substring" => {
            arity::<S>(name, args, 1, 2);
            text(crate::string::substring(
                s,
                required_int::<S>(name, args, 0),
                int_arg::<S>(name, args, 1),
            ))
        }
        _ => fail::<S>(format!("String has no method {}", name)),
    }
}

/// Check whether a dynamic field exists on a `Dynamic` receiver.
///
/// Semantics:
/// - If `obj` is a boxed `HxRef<anon::Anon>`: returns whether the field key exists.
/// - If `obj` holds a class instance: whether its generated field table has the field.
/// - Otherwise: returns `false`.
#[inline]
pub fn field_has(obj: &Dynamic, key: &str) -> bool {
    if let Some(a) = obj.downcast_ref::<crate::cell::HxRef<crate::anon::Anon>>() {
        return crate::anon::anon_has(a, key);
    }
    payload_field_get(obj, key).is_some()
}

/// `Reflect.deleteField(obj, key)`: whether the record had the field, which is gone afterwards. The fields
/// of a class instance are fixed.
pub fn field_delete(obj: &Dynamic, key: &str) -> bool {
    obj.downcast_ref::<crate::cell::HxRef<crate::anon::Anon>>()
        .is_some_and(|a| a.borrow_mut().remove(key))
}

/// `Reflect.copy(obj)`: a new record with the same field values, or null for null.
pub fn record_copy(obj: &Dynamic) -> Dynamic {
    match obj.downcast_ref::<crate::cell::HxRef<crate::anon::Anon>>() {
        Some(a) => {
            let copy = a.borrow().clone();
            Dynamic::from_ref_with_text(crate::cell::HxRef::new(copy))
        }
        None if obj.is_null() => Dynamic::null(),
        None => throw_text(format!("{} is not a record", obj.to_haxe_string())),
    }
}

/// Write a dynamic field into a `Dynamic` receiver.
///
/// Semantics:
/// - If `obj` is an anonymous object: sets the field value.
/// - If `obj` holds a class instance: stores the value in the instance field through the class's own
///   generated code (haxe_rust-6tyc), without calling a property setter. A value that does not fit the
///   field throws a Haxe exception.
/// - Otherwise: throws (mirrors other targets where setting on non-object is an error).
#[inline]
pub fn field_set(obj: &Dynamic, key: &str, value: Dynamic) {
    if let Some(a) = obj.downcast_ref::<crate::cell::HxRef<crate::anon::Anon>>() {
        crate::anon::anon_set(a, key, value);
        return;
    }
    if let Some(payload) = obj.0.as_ref() {
        match (obj.1.field_set)(payload.as_ref().as_any(), key, &value) {
            Ok(true) => return,
            Ok(false) => {}
            Err(message) => exception::throw(Dynamic::from(message)),
        }
    } else {
        throw_text(String::from("Null Access"));
    }
    exception::throw(Dynamic::from(format!(
        "Dynamic field write on unsupported receiver (field: {key})"
    )));
}

/// The field `key` of `object`, for a record that is a view of it.
pub(crate) fn object_field(object: &Dynamic, key: &str) -> Option<Dynamic> {
    payload_field_get(object, key).or_else(|| match key {
        "length" => text_or_array_length(object),
        _ => None,
    })
}

/// `length` of a string or array held in `Dynamic` (for example a `Json.parse` result).
fn text_or_array_length(value: &Dynamic) -> Option<Dynamic> {
    let length = match as_str(value) {
        Some(text) => crate::string::len(text),
        None => array_len(value)?,
    };
    Some(Dynamic::from(length))
}

/// The field `key` of a class instance held in `obj`, read through its `PayloadOps`.
fn payload_field_get(obj: &Dynamic, key: &str) -> Option<Dynamic> {
    let payload = obj.0.as_ref()?;
    (obj.1.field_get)(payload.as_ref().as_any(), key)
}

// Numeric and ordering operators on `Dynamic` values (haxe_rust-d61q).
//
// Why
// - Haxe lets code that handles parsed JSON use `+`, `-`, `<`, `+=`, and `Std.int` on `Dynamic`
//   values, and decides at run time what the payload is. Rust has no operators on `Dynamic`, so the
//   compiler lowers these operations to the helpers below.
//
// What
// - `add` and its typed-operand forms: string concatenation when either side holds a String,
//   wrapping `Int` addition when both hold an Int, wrapping 64-bit addition when one holds a native
//   `haxe.Int64` and the other an Int or Int64, otherwise `Float` addition.
// - `sub`, `mul`, `rem` and their typed-operand forms, for `d -= v` on a Dynamic `d`: the same Int,
//   Int64, and Float rules without the string case, so an Int stays an Int.
// - `to_f64` and `to_int`: read a Dynamic number as `Float` or `Int`.
// - `neg`: unary minus; an Int stays an Int.
// - `order` and its typed-operand forms, tested with `lt`, `le`, `gt`, `ge`: `<`, `<=`, `>`, `>=`.
//
// How
// - Every helper borrows its Dynamic operands, so a Dynamic local stays usable afterwards.
// - A payload that does not fit the operation throws a Haxe exception (catchable with `try`/`catch`),
//   never a Rust panic. A null arithmetic operand throws "Null Access", like the other Dynamic-to-number
//   conversions. A comparison without an order (a null and a value, mixed kinds, NaN) is `false`, as
//   on the Haxe interpreter.

fn holds_text(value: &Dynamic) -> bool {
    value.downcast_ref::<String>().is_some()
        || value.downcast_ref::<crate::string::HxString>().is_some()
}

fn integer_payload(value: &Dynamic) -> Option<i64> {
    if let Some(v) = value.downcast_ref::<i32>() {
        return Some(i64::from(*v));
    }
    value.downcast_ref::<i64>().copied()
}

fn number_payload(value: &Dynamic) -> Option<f64> {
    if let Some(v) = value.downcast_ref::<f64>() {
        return Some(*v);
    }
    if let Some(v) = value.downcast_ref::<i32>() {
        return Some(f64::from(*v));
    }
    value.downcast_ref::<i64>().map(|v| *v as f64)
}

pub(crate) fn throw_text(text: String) -> ! {
    exception::throw(Dynamic::from(text))
}

/// Haxe `a + b` where an operand is `Dynamic`; see the comment above for the rules. The compiler
/// converts the result to the expected type afterwards.
pub fn add(a: &Dynamic, b: &Dynamic) -> Dynamic {
    if holds_text(a) || holds_text(b) {
        return Dynamic::from(format!("{}{}", a.to_haxe_string(), b.to_haxe_string()));
    }
    if let (Some(x), Some(y)) = (a.downcast_ref::<i32>(), b.downcast_ref::<i32>()) {
        return Dynamic::from(x.wrapping_add(*y));
    }
    if a.downcast_ref::<i64>().is_some() || b.downcast_ref::<i64>().is_some() {
        if let (Some(x), Some(y)) = (integer_payload(a), integer_payload(b)) {
            return Dynamic::from(x.wrapping_add(y));
        }
    }
    match (number_payload(a), number_payload(b)) {
        (Some(x), Some(y)) => Dynamic::from(x + y),
        _ => throw_text(format!(
            "Invalid operation: {} + {}",
            a.to_haxe_string(),
            b.to_haxe_string()
        )),
    }
}

/// `dynamic + int`; see [`add`].
pub fn add_i32(a: &Dynamic, b: i32) -> Dynamic {
    add(a, &Dynamic::from(b))
}

/// `int + dynamic`; see [`add`].
pub fn i32_add(a: i32, b: &Dynamic) -> Dynamic {
    add(&Dynamic::from(a), b)
}

/// `dynamic + float`; see [`add`].
pub fn add_f64(a: &Dynamic, b: f64) -> Dynamic {
    add(a, &Dynamic::from(b))
}

/// `float + dynamic`; see [`add`].
pub fn f64_add(a: f64, b: &Dynamic) -> Dynamic {
    add(&Dynamic::from(a), b)
}

/// `a op b` on two Dynamic numbers: Int with Int gives an Int, an Int64 with an Int or Int64 gives
/// an Int64 (both when `int`/`long` give a value), anything else numeric gives a Float.
fn numeric_operation(
    a: &Dynamic,
    b: &Dynamic,
    symbol: &str,
    int: fn(i32, i32) -> Option<i32>,
    long: fn(i64, i64) -> Option<i64>,
    float: fn(f64, f64) -> f64,
) -> Dynamic {
    if let (Some(x), Some(y)) = (a.downcast_ref::<i32>(), b.downcast_ref::<i32>()) {
        if let Some(v) = int(*x, *y) {
            return Dynamic::from(v);
        }
    }
    if a.downcast_ref::<i64>().is_some() || b.downcast_ref::<i64>().is_some() {
        if let (Some(x), Some(y)) = (integer_payload(a), integer_payload(b)) {
            if let Some(v) = long(x, y) {
                return Dynamic::from(v);
            }
        }
    }
    match (number_payload(a), number_payload(b)) {
        (Some(x), Some(y)) => Dynamic::from(float(x, y)),
        _ if a.is_null() || b.is_null() => throw_text(String::from("Null Access")),
        _ => throw_text(format!(
            "Invalid operation: {} {symbol} {}",
            a.to_haxe_string(),
            b.to_haxe_string()
        )),
    }
}

/// Haxe `a - b` stored back into a Dynamic (`d -= v`); see [`numeric_operation`].
pub fn sub(a: &Dynamic, b: &Dynamic) -> Dynamic {
    numeric_operation(
        a,
        b,
        "-",
        |x, y| Some(x.wrapping_sub(y)),
        |x, y| Some(x.wrapping_sub(y)),
        |x, y| x - y,
    )
}

/// Haxe `a * b` stored back into a Dynamic (`d *= v`); see [`numeric_operation`].
pub fn mul(a: &Dynamic, b: &Dynamic) -> Dynamic {
    numeric_operation(
        a,
        b,
        "*",
        |x, y| Some(x.wrapping_mul(y)),
        |x, y| Some(x.wrapping_mul(y)),
        |x, y| x * y,
    )
}

/// Haxe `a % b` stored back into a Dynamic (`d %= v`); an Int remainder by zero gives NaN as a
/// Float; see [`numeric_operation`].
pub fn rem(a: &Dynamic, b: &Dynamic) -> Dynamic {
    // Only a zero divisor falls back to Float; `MIN % -1` is the Int 0, not an overflow.
    numeric_operation(
        a,
        b,
        "%",
        |x, y| (y != 0).then(|| x.wrapping_rem(y)),
        |x, y| (y != 0).then(|| x.wrapping_rem(y)),
        |x, y| x % y,
    )
}

/// `dynamic - int`; see [`sub`].
pub fn sub_i32(a: &Dynamic, b: i32) -> Dynamic {
    sub(a, &Dynamic::from(b))
}

/// `dynamic - float`; see [`sub`].
pub fn sub_f64(a: &Dynamic, b: f64) -> Dynamic {
    sub(a, &Dynamic::from(b))
}

/// `dynamic * int`; see [`mul`].
pub fn mul_i32(a: &Dynamic, b: i32) -> Dynamic {
    mul(a, &Dynamic::from(b))
}

/// `dynamic * float`; see [`mul`].
pub fn mul_f64(a: &Dynamic, b: f64) -> Dynamic {
    mul(a, &Dynamic::from(b))
}

/// `dynamic % int`; see [`rem`].
pub fn rem_i32(a: &Dynamic, b: i32) -> Dynamic {
    rem(a, &Dynamic::from(b))
}

/// `dynamic % float`; see [`rem`].
pub fn rem_f64(a: &Dynamic, b: f64) -> Dynamic {
    rem(a, &Dynamic::from(b))
}

/// A Dynamic number as a Haxe `Float`. Null throws "Null Access"; a payload that is not a number
/// throws "Invalid operation".
pub fn to_f64(value: &Dynamic) -> f64 {
    if let Some(v) = number_payload(value) {
        return v;
    }
    if value.is_null() {
        throw_text(String::from("Null Access"));
    }
    throw_text(format!(
        "Invalid operation: {} is not a number",
        value.to_haxe_string()
    ))
}

/// A Dynamic number as a Haxe `Int`: an Int as it is, a Float truncated toward zero as `Std.int`
/// does, a native Int64 when it fits ("Overflow" otherwise). Null and other payloads throw as in
/// [`to_f64`].
pub fn to_int(value: &Dynamic) -> i32 {
    if let Some(v) = value.downcast_ref::<i32>() {
        return *v;
    }
    if let Some(v) = value.downcast_ref::<i64>() {
        return i32::try_from(*v).unwrap_or_else(|_| throw_text(String::from("Overflow")));
    }
    to_f64(value) as i32
}

/// The class instance, function or record in a non-null `Dynamic` as a reference of type `T`.
///
/// Why / What / How
/// - An instance of a class can be boxed as its own class, as a base class or as an interface, and is read
///   back as any of them (haxe_rust-j36d). The exact form costs one type check. Otherwise the object
///   converts itself (`HxObject::__hx_convert`).
/// - A value that has not the requested type throws a catchable Haxe exception.
#[inline]
pub fn to_ref<T: crate::hxref::HxNullRef + Clone + 'static>(value: &Dynamic) -> T {
    try_ref(value).unwrap_or_else(|| {
        if value.is_null() {
            throw_text(String::from("Null Access"));
        }
        cast_failure(value.to_haxe_string())
    })
}

/// `Std.downcast(value, T)` for a value of any type: null when it does not hold a `T`.
pub fn downcast<T: crate::hxref::HxNullRef + Clone + 'static>(value: &Dynamic) -> T {
    try_ref(value).unwrap_or_else(T::hx_null)
}

/// [`to_ref`] that answers `None` for null and for a value of another type. A typed `catch` uses it.
#[inline]
pub fn try_ref<T: crate::hxref::HxNullRef + Clone + 'static>(value: &Dynamic) -> Option<T> {
    match value.downcast_ref::<T>() {
        Some(exact) => Some(exact.clone()),
        None => T::hx_from_other_form(value),
    }
}

/// The array in `value` as an `Array<T>`: the array itself when it has that type, else a new array with each
/// element converted, such as the untyped array of a parsed JSON text. Null stays null.
pub fn to_array<T: Clone + Send + Sync + 'static>(
    value: &Dynamic,
    convert: fn(Dynamic) -> T,
) -> Array<T> {
    if let Some(exact) = value.downcast_ref::<Array<T>>() {
        return exact.clone();
    }
    if value.is_null() {
        return Array::null();
    }
    let Some((array, elements)) = value.as_array() else {
        cast_failure(value.to_haxe_string())
    };
    let length = elements.len(array);
    let items =
        (0..length).map(|index| convert(elements.get(array, index).unwrap_or_else(Dynamic::null)));
    Array::from_vec(items.collect())
}

/// The array in `value` as an `Array<T>`, for generic code that does not know `T`:
/// `function load<T>(text):T return haxe.Json.parse(text)`.
///
/// The elements of a new array can be plain values, records, the same with null, and up to four levels of
/// arrays of those, which is what untyped data holds. An element of another kind must have the type `T` already.
pub fn to_open_array<T: Any + Clone>(value: &Dynamic) -> Array<T> {
    if let Some(exact) = value.downcast_ref::<Array<T>>() {
        return exact.clone();
    }
    if value.is_null() {
        return Array::null();
    }
    let Some((array, elements)) = value.as_array() else {
        cast_failure(value.to_haxe_string())
    };
    let items = (0..elements.len(array)).map(|index| {
        let item = elements.get(array, index).unwrap_or_else(Dynamic::null);
        if let Some(exact) = item.downcast_ref::<T>() {
            return exact.clone();
        }
        let plain = plain_as(std::any::TypeId::of::<T>(), &item);
        match plain.as_deref().and_then(|plain| plain.downcast_ref::<T>()) {
            Some(plain) => plain.clone(),
            None => cast_failure(value.to_haxe_string()),
        }
    });
    Array::from_vec(items.collect())
}

/// `value` as the plain type `wanted`, for [`to_open_array`]. It works on type ids, so that this runtime
/// crate compiles it once instead of each program once for each type.
fn plain_as(wanted: std::any::TypeId, value: &Dynamic) -> Option<Box<dyn Any>> {
    use std::any::TypeId;
    type Record = HxRef<crate::anon::Anon>;
    type Read<K> = fn(&Dynamic) -> Option<K>;

    fn array<K: Any + Clone>(
        value: &Dynamic,
        read: impl Fn(&Dynamic) -> Option<K>,
    ) -> Option<Array<K>> {
        if let Some(exact) = value.downcast_ref::<Array<K>>() {
            return Some(exact.clone());
        }
        if value.is_null() {
            return Some(Array::null());
        }
        let (array, elements) = value.as_array()?;
        let items: Option<Vec<K>> = (0..elements.len(array))
            .map(|index| read(&elements.get(array, index).unwrap_or_else(Dynamic::null)))
            .collect();
        items.map(Array::from_vec)
    }
    fn levels<K: Any + Clone>(
        wanted: TypeId,
        value: &Dynamic,
        read: Read<K>,
    ) -> Option<Box<dyn Any>> {
        let one = |value: &Dynamic| array(value, read);
        let two = |value: &Dynamic| array(value, one);
        let three = |value: &Dynamic| array(value, two);
        if wanted == TypeId::of::<K>() {
            return Some(Box::new(read(value)?));
        }
        if wanted == TypeId::of::<Array<K>>() {
            return Some(Box::new(one(value)?));
        }
        if wanted == TypeId::of::<Array<Array<K>>>() {
            return Some(Box::new(two(value)?));
        }
        if wanted == TypeId::of::<Array<Array<Array<K>>>>() {
            return Some(Box::new(three(value)?));
        }
        None
    }
    fn plain<K: Any + Clone>(value: &Dynamic) -> Option<K> {
        value
            .downcast_ref::<K>()
            .cloned()
            .or_else(|| crate::anon::converted(value))
    }
    fn nullable<K: Any + Clone>(value: &Dynamic) -> Option<Option<K>> {
        if value.is_null() {
            return Some(None);
        }
        plain(value).map(Some)
    }

    levels::<Dynamic>(wanted, value, |value| Some(value.clone()))
        .or_else(|| levels::<i32>(wanted, value, plain))
        .or_else(|| levels::<f64>(wanted, value, plain))
        .or_else(|| levels::<bool>(wanted, value, plain))
        .or_else(|| levels::<String>(wanted, value, plain))
        .or_else(|| levels::<crate::string::HxString>(wanted, value, plain))
        .or_else(|| levels::<Record>(wanted, value, try_ref))
        .or_else(|| levels::<Option<i32>>(wanted, value, nullable))
        .or_else(|| levels::<Option<f64>>(wanted, value, nullable))
        .or_else(|| levels::<Option<bool>>(wanted, value, nullable))
        .or_else(|| levels::<Option<String>>(wanted, value, nullable))
}

/// [`to_array`] for records that [`crate::anon::convert_record`] converts, and for arrays of them. An array
/// that has this type may hold records that were read as another record type, so `convert` sees them too.
pub fn to_record_array<T>(value: &Dynamic, convert: fn(Dynamic) -> T) -> Array<T>
where
    T: hxref::HxRefLike + Clone + Send + Sync + 'static,
{
    if let Some(exact) = value.downcast_ref::<Array<T>>() {
        for item in exact.to_vec() {
            convert(Dynamic::from_ref(item));
        }
    }
    to_array(value, convert)
}

#[cold]
pub(crate) fn cast_failure(value: String) -> ! {
    throw_text(format!("Cast error: {value} has another type"))
}

/// Haxe `-value` for a Dynamic number; an Int or Int64 stays an integer.
pub fn neg(value: &Dynamic) -> Dynamic {
    if let Some(v) = value.downcast_ref::<i32>() {
        return Dynamic::from(v.wrapping_neg());
    }
    if let Some(v) = value.downcast_ref::<i64>() {
        return Dynamic::from(v.wrapping_neg());
    }
    Dynamic::from(-to_f64(value))
}

/// The order of two Dynamic values: numbers by value, strings by text, `false` before `true`, and
/// two nulls or the same object as equal. `None` when they have no order (a null and a value, mixed
/// kinds, NaN), so every comparison of them is `false`.
pub fn order(a: &Dynamic, b: &Dynamic) -> Option<std::cmp::Ordering> {
    if let (Some(x), Some(y)) = (integer_payload(a), integer_payload(b)) {
        return Some(x.cmp(&y));
    }
    if let (Some(x), Some(y)) = (number_payload(a), number_payload(b)) {
        return x.partial_cmp(&y);
    }
    if let (Some(x), Some(y)) = (as_str(a), as_str(b)) {
        return Some(x.cmp(y));
    }
    if let (Some(x), Some(y)) = (a.downcast_ref::<bool>(), b.downcast_ref::<bool>()) {
        return Some(x.cmp(y));
    }
    // Two nulls, or the same object, are equal, so `<=` and `>=` hold, as on the Haxe interpreter.
    if eq(a, b) {
        return Some(std::cmp::Ordering::Equal);
    }
    None
}

/// The order of a Dynamic value and a number; see [`order`].
pub fn order_f64(a: &Dynamic, b: f64) -> Option<std::cmp::Ordering> {
    number_payload(a).and_then(|x| x.partial_cmp(&b))
}

/// The order of a number and a Dynamic value; see [`order`].
pub fn f64_order(a: f64, b: &Dynamic) -> Option<std::cmp::Ordering> {
    number_payload(b).and_then(|y| a.partial_cmp(&y))
}

/// `<` from an [`order`] result.
pub fn lt(order: Option<std::cmp::Ordering>) -> bool {
    matches!(order, Some(std::cmp::Ordering::Less))
}

/// `<=` from an [`order`] result.
pub fn le(order: Option<std::cmp::Ordering>) -> bool {
    matches!(
        order,
        Some(std::cmp::Ordering::Less | std::cmp::Ordering::Equal)
    )
}

/// `>` from an [`order`] result.
pub fn gt(order: Option<std::cmp::Ordering>) -> bool {
    matches!(order, Some(std::cmp::Ordering::Greater))
}

/// `>=` from an [`order`] result.
pub fn ge(order: Option<std::cmp::Ordering>) -> bool {
    matches!(
        order,
        Some(std::cmp::Ordering::Greater | std::cmp::Ordering::Equal)
    )
}

/// `==` on two `Dynamic` values is Haxe's equality (`eq`). A generated enum whose argument is
/// Dynamic derives `PartialEq` through this (haxe_rust-t5jx).
impl PartialEq for Dynamic {
    #[inline]
    fn eq(&self, other: &Self) -> bool {
        eq(self, other)
    }
}

/// Haxe-style equality for `Dynamic`.
///
/// Why
/// - Haxe allows comparing `Dynamic` values with `==` / `!=`.
/// - The serializer cache (`haxe.Serializer.serializeRef`) relies on `Dynamic` equality to detect
///   repeated references.
///
/// What
/// - Compares common primitives by value; an Int, Float, and Int64 compare by numeric value.
/// - Compares common reference-like values (arrays, anon objects, dyn objects, bytes) by identity.
/// - Compares enum values by content, as typed enum values compare in generated Rust. Haxe compares
///   constructors with arguments by identity, so two separately built equal values differ there
///   (haxe_rust-3tqm).
///
/// How
/// - Uses `downcast_ref` for concrete cases.
/// - Falls back to `false` for unknown/unsupported dynamic payloads.
#[inline]
pub fn eq(a: &Dynamic, b: &Dynamic) -> bool {
    if a.is_null() && b.is_null() {
        return true;
    }
    if a.is_null() || b.is_null() {
        return false;
    }

    if let (Some(x), Some(y)) = (a.downcast_ref::<i32>(), b.downcast_ref::<i32>()) {
        return x == y;
    }
    if let (Some(x), Some(y)) = (a.downcast_ref::<f64>(), b.downcast_ref::<f64>()) {
        return x == y;
    }
    if let (Some(x), Some(y)) = (a.downcast_ref::<i64>(), b.downcast_ref::<i64>()) {
        return x == y;
    }
    // A native `haxe.Int64` and an `Int` with the same value are equal, as on Haxe's JVM target.
    if let (Some(x), Some(y)) = (a.downcast_ref::<i64>(), b.downcast_ref::<i32>()) {
        return *x == i64::from(*y);
    }
    if let (Some(x), Some(y)) = (a.downcast_ref::<i32>(), b.downcast_ref::<i64>()) {
        return i64::from(*x) == *y;
    }
    // An Int and a Float with the same value are equal, as in Haxe (`3 == 3.0`) (haxe_rust-q8m6).
    if let (Some(x), Some(y)) = (number_payload(a), number_payload(b)) {
        return x == y;
    }
    if let (Some(x), Some(y)) = (a.downcast_ref::<bool>(), b.downcast_ref::<bool>()) {
        return x == y;
    }
    // Text is compared by its content: in metal a literal is a `String` and a parsed value an `HxString`.
    if let (Some(x), Some(y)) = (as_str(a), as_str(b)) {
        return x == y;
    }

    // Reference-like values (arrays, objects, bytes, etc.) are identity-equal in Haxe.
    // When boxed via `Dynamic::from_ref`, we can compare their stored pointer identities.
    if a.ptr_usize() != 0 && b.ptr_usize() != 0 {
        return a.ptr_usize() == b.ptr_usize();
    }

    match (&a.0, &b.0) {
        (Some(x), Some(y)) => (a.1.equals)(x.as_ref().as_any(), y.as_ref().as_any()),
        _ => false,
    }
}

/// Dynamic indexing helper for numeric indices (`obj[index]` where `obj:Dynamic` and `index:Int`).
///
/// Haxe semantics:
/// - Out-of-bounds and negative indices return `null` (not a panic).
#[inline]
pub fn index_get_i32(obj: &Dynamic, index: i32) -> Dynamic {
    if obj.is_null() || index < 0 {
        return Dynamic::null();
    }
    if let Some((array, elements)) = obj.as_array() {
        return elements
            .get(array, index as usize)
            .unwrap_or_else(Dynamic::null);
    }
    Dynamic::null()
}

/// Dynamic indexing helper for string keys (`obj["field"]` where `obj:Dynamic` and `field:String`).
///
/// Notes
/// - This is used by some upstream std code as a low-level "field get" on `Dynamic`.
/// - For arrays, this handles `"length"` specially.
#[inline]
pub fn index_get_str(obj: &Dynamic, key: &str) -> Dynamic {
    if obj.is_null() {
        return Dynamic::null();
    }

    // `field_get` answers `length` for strings and arrays.
    field_get(obj, key)
}

/// Dynamic indexing helper when the index expression itself is dynamic.
#[inline]
pub fn index_get_dyn(obj: &Dynamic, index: &Dynamic) -> Dynamic {
    if let Some(i) = index.downcast_ref::<i32>() {
        return index_get_i32(obj, *i);
    }
    if let Some(s) = index.downcast_ref::<String>() {
        return index_get_str(obj, s.as_str());
    }
    if let Some(s) = index.downcast_ref::<crate::string::HxString>() {
        return index_get_str(obj, s.as_str());
    }
    Dynamic::null()
}

fn enum_answer<T>(value: &Dynamic, ask: impl FnOnce(&dyn HxToString) -> Option<T>) -> T {
    let Some(payload) = value.0.as_ref() else {
        throw_text(String::from("Null Access"));
    };
    (value.1.enum_value)(payload.as_ref().as_any())
        .and_then(ask)
        .unwrap_or_else(|| throw_text(format!("{} is not an enum value", value.to_haxe_string())))
}

/// `Reflect.isEnumValue(value)`.
pub fn is_enum_value(value: &Dynamic) -> bool {
    value
        .0
        .as_ref()
        .is_some_and(|payload| (value.1.enum_value)(payload.as_ref().as_any()).is_some())
}

/// `Type.enumConstructor(value)`.
pub fn enum_name(value: &Dynamic) -> &'static str {
    enum_answer(value, |v| v.__hx_enum_name())
}

/// `Type.enumIndex(value)`.
pub fn enum_index(value: &Dynamic) -> i32 {
    enum_answer(value, |v| v.__hx_enum_index())
}

/// `Type.enumParameters(value)`.
pub fn enum_parameters(value: &Dynamic) -> Vec<Dynamic> {
    enum_answer(value, |v| v.__hx_enum_parameters())
}

/// The order of two keys of a map with enum keys: by constructor, then by arguments.
///
/// Enum arguments have any type, so only their untyped values can be compared. Two values without an
/// order, such as different objects, are never equal.
pub fn compare_enum_keys(a: &Dynamic, b: &Dynamic) -> i32 {
    let (left, right) = if is_enum_value(a) && is_enum_value(b) {
        let by_constructor = enum_index(a) - enum_index(b);
        if by_constructor != 0 {
            return by_constructor;
        }
        (enum_parameters(a), enum_parameters(b))
    } else {
        match (a.as_array(), b.as_array()) {
            (Some((left, left_elements)), Some((right, right_elements))) => {
                let longer = left_elements.len(left) as i32 - right_elements.len(right) as i32;
                if longer != 0 {
                    return longer;
                }
                (
                    untyped_array::values(left_elements, left),
                    untyped_array::values(right_elements, right),
                )
            }
            _ => return order(a, b).map_or(-1, |order| order as i32),
        }
    };
    left.iter()
        .zip(&right)
        .map(|(a, b)| compare_enum_keys(a, b))
        .find(|order| *order != 0)
        .unwrap_or(0)
}

/// `obj[index] = value` where only the running program knows what `obj` holds.
///
/// An array converts the value to its element type. A value that the array cannot hold throws, as a typed
/// field does in `field_set`. A text index writes the field of that name.
pub fn index_set(obj: &Dynamic, index: &Dynamic, value: Dynamic) {
    if obj.is_null() {
        throw_text(String::from("Null Access"));
    }
    if let Some(key) = as_str(index) {
        return field_set(obj, key, value);
    }
    let Some((array, elements)) = obj.as_array() else {
        throw_text(format!(
            "Cannot store {} in {}",
            value.to_haxe_string(),
            obj.to_haxe_string()
        ));
    };
    elements.set(array, to_int(index) as usize, value);
}

/// `value` itself, or the exception that a member access on null throws.
pub fn not_null(value: &Dynamic) -> &Dynamic {
    if value.is_null() {
        throw_text(String::from("Null Access"));
    }
    value
}

/// `object.name(arguments...)` where only the running program knows what `object` holds. `S` is the
/// program's String type.
pub fn call_method<S>(object: &Dynamic, name: &str, arguments: Vec<Dynamic>) -> Dynamic
where
    S: From<String> + Clone + Send + Sync + 'static,
{
    if let Some(text) = as_str(object) {
        return call_string_method::<S>(text, name, &arguments);
    }
    if let Some((array, elements)) = object.as_array() {
        let boxed = |text| Dynamic::from(S::from(text));
        if let Some(result) =
            untyped_array::call_method(object, elements, array, name, &arguments, boxed)
        {
            return result;
        }
    }
    call(&field_get(object, name), arguments)
}

/// Boxes an array whose element type is a type parameter in generated code.
///
/// `ops` come from the type given for the parameter. Arrays of numbers, booleans and text keep the
/// operations that the runtime has for them, which can also store elements.
pub fn from_open_array<T: Clone + Send + Sync + 'static>(
    array: crate::array::Array<T>,
    ops: &'static PayloadOps,
) -> Dynamic {
    if untyped_array::basic(&array).is_some() {
        from_ref(array)
    } else {
        from_array(array, ops)
    }
}

/// Boxes an array with its element access.
pub fn from_array<T: Clone + Send + Sync + 'static>(
    array: crate::array::Array<T>,
    ops: &'static PayloadOps,
) -> Dynamic {
    let ptr = hxref::HxRefLike::ptr_usize(&array);
    if ptr == 0 {
        return Dynamic::null();
    }
    Dynamic(Some(Box::new(array)), ops, ptr, None)
}

#[cfg(test)]
mod tests {
    use crate::array::Array;
    use crate::cell::{HxCell, HxDynRef, HxRef};

    use super::{
        as_str, call_string_method, eq, field_get, field_has, field_set, index_get_i32, to_ref, Any,
    };
    use super::{Dynamic, HxObject, HxToString};

    #[test]
    fn enum_payloads_compare_by_content() {
        #[derive(Clone, PartialEq)]
        enum Color {
            Rgb(i32),
            Red,
        }
        #[derive(Clone, PartialEq)]
        struct Other;
        impl HxToString for Color {
            fn __hx_to_string(&self) -> String {
                String::from("color")
            }
        }
        impl HxToString for Other {
            fn __hx_to_string(&self) -> String {
                String::from("color")
            }
        }
        let boxed = |c: Color| Dynamic::from_value_with_type_id(c, 7);
        let rgb = boxed(Color::Rgb(1));
        assert!(eq(&rgb, &rgb.clone()));
        assert!(eq(&boxed(Color::Red), &boxed(Color::Red)));
        assert!(!eq(&rgb, &boxed(Color::Rgb(2))));
        assert!(!eq(&rgb, &boxed(Color::Red)));
        // Another payload type is never equal, whichever side it is on, even with the same type id.
        let other = Dynamic::from_value_with_type_id(Other, 7);
        assert!(!eq(&rgb, &other) && !eq(&other, &rgb));
        assert!(!eq(&rgb, &Dynamic::from(1i32)) && !eq(&Dynamic::from(1i32), &rgb));
        assert!(!eq(&rgb, &Dynamic::null()));
    }

    #[test]
    fn dynamic_operators_follow_haxe_runtime_rules() {
        let int = |d: Dynamic| d.downcast_ref::<i32>().copied();
        let float = |d: Dynamic| d.downcast_ref::<f64>().copied();
        assert_eq!(
            int(super::add(&Dynamic::from(2i32), &Dynamic::from(3i32))),
            Some(5)
        );
        assert_eq!(float(super::add_f64(&Dynamic::from(2i32), 0.5)), Some(2.5));
        assert_eq!(
            float(super::f64_add(0.5, &Dynamic::from(1.0f64))),
            Some(1.5)
        );
        assert_eq!(
            super::i32_add(1, &Dynamic::from(String::from("x"))).to_haxe_string(),
            "1x"
        );
        assert_eq!(
            int(super::add_i32(&Dynamic::from(i32::MAX), 1)),
            Some(i32::MIN)
        );
        assert_eq!(
            super::add_i32(&Dynamic::from(4_294_967_298i64), 2)
                .downcast_ref::<i64>()
                .copied(),
            Some(4_294_967_300)
        );
        assert_eq!(super::to_f64(&Dynamic::from(3i32)), 3.0);
        assert_eq!(super::to_int(&Dynamic::from(-2.9f64)), -2);
        assert_eq!(int(super::neg(&Dynamic::from(6i32))), Some(-6));
        assert!(super::lt(super::order(
            &Dynamic::from(1i32),
            &Dynamic::from(1.5f64)
        )));
        assert!(super::ge(super::order(
            &Dynamic::from(String::from("t")),
            &Dynamic::from(String::from("s"))
        )));
        assert!(!super::lt(super::order(
            &Dynamic::null(),
            &Dynamic::from(1i32)
        )));
        assert!(!super::ge(super::order_f64(
            &Dynamic::from(String::from("s")),
            1.0
        )));
        assert!(super::gt(super::f64_order(2.0, &Dynamic::from(1i32))));
        assert!(!super::le(super::f64_order(f64::NAN, &Dynamic::from(1i32))));
        assert!(super::ge(super::order(&Dynamic::null(), &Dynamic::null())));
        assert!(super::gt(super::order(
            &Dynamic::from(true),
            &Dynamic::from(false)
        )));
        assert_eq!(int(super::sub_i32(&Dynamic::from(3i32), 1)), Some(2));
        assert_eq!(
            int(super::mul(&Dynamic::from(3i32), &Dynamic::from(4i32))),
            Some(12)
        );
        assert_eq!(float(super::sub_f64(&Dynamic::from(3i32), 0.5)), Some(2.5));
        assert_eq!(int(super::rem_i32(&Dynamic::from(7i32), 3)), Some(1));
        assert!(float(super::rem_i32(&Dynamic::from(7i32), 0)).is_some_and(f64::is_nan));
        assert_eq!(int(super::rem_i32(&Dynamic::from(i32::MIN), -1)), Some(0));
        assert!(super::eq(&Dynamic::from(3i32), &Dynamic::from(3.0f64)));
        assert!(!super::eq(&Dynamic::from(3i32), &Dynamic::from(3.5f64)));
    }

    #[test]
    fn dynamic_operators_throw_haxe_exceptions_for_wrong_payloads() {
        let not_number =
            crate::exception::catch_unwind(|| super::to_f64(&Dynamic::from(String::from("s"))));
        assert!(not_number
            .expect_err("a String is not a number")
            .to_haxe_string()
            .contains("Invalid operation"));
        let null = crate::exception::catch_unwind(|| super::to_int(&Dynamic::null()));
        assert_eq!(
            null.expect_err("null throws").to_haxe_string(),
            "Null Access"
        );
        let bad_add = crate::exception::catch_unwind(|| super::add_i32(&Dynamic::from(true), 1));
        assert_eq!(
            bad_add.expect_err("Bool + Int throws").to_haxe_string(),
            "Invalid operation: true + 1"
        );
    }

    #[test]
    fn downcast_and_to_haxe_string_work() {
        let d = Dynamic::from(String::from("hi"));
        let any = d.0.as_ref().unwrap().as_any();
        assert!(any.is::<String>(), "expected Any to be String");
        assert_eq!(any.downcast_ref::<String>().unwrap().as_str(), "hi");
        assert_eq!(
            d.0.as_ref()
                .unwrap()
                .as_any()
                .downcast_ref::<String>()
                .unwrap()
                .as_str(),
            "hi"
        );
        assert_eq!(d.downcast_ref::<String>().unwrap().as_str(), "hi");
        assert_eq!(d.to_haxe_string(), "hi");

        let d2 = Dynamic::from(123i32);
        assert_eq!(d2.to_haxe_string(), "123");

        let dn = Dynamic::null();
        assert_eq!(dn.to_haxe_string(), "null");
    }

    #[test]
    fn owned_downcast_works() {
        let d = Dynamic::from(String::from("boom"));
        assert!(
            d.downcast_ref::<String>().is_some(),
            "downcast_ref should see String"
        );
        assert!(
            d.0.as_ref().unwrap().as_any().is::<String>(),
            "as_any().is::<String>() should be true"
        );
        let s = d
            .downcast::<String>()
            .expect("downcast String should succeed");
        assert_eq!(s.as_str(), "boom");

        let d2 = Dynamic::from(123i32);
        assert!(
            d2.downcast::<String>().is_err(),
            "downcast wrong type should fail"
        );
    }

    #[test]
    fn owned_downcast_on_null_fails() {
        let dn = Dynamic::null();
        assert!(
            dn.downcast::<String>().is_err(),
            "downcast on null should fail"
        );
    }

    #[test]
    fn dynamic_eq_primitives_work() {
        assert!(eq(&Dynamic::null(), &Dynamic::null()));
        assert!(!eq(&Dynamic::null(), &Dynamic::from(1i32)));
        assert!(eq(&Dynamic::from(1i32), &Dynamic::from(1i32)));
        assert!(!eq(&Dynamic::from(1i32), &Dynamic::from(2i32)));
        assert!(eq(
            &Dynamic::from(String::from("x")),
            &Dynamic::from(String::from("x"))
        ));
    }

    #[test]
    fn dynamic_eq_array_identity_works() {
        let a = Array::<Dynamic>::new();
        a.push(Dynamic::from(1i32));
        let b = a.clone();
        assert!(eq(&Dynamic::from_ref(a), &Dynamic::from_ref(b)));
    }

    fn text_of(value: &Dynamic) -> String {
        as_str(value).expect("a string result").to_string()
    }

    #[test]
    fn string_methods_on_dynamic_strings_match_haxe() {
        use crate::string::HxString;
        for receiver in [
            Dynamic::from(String::from("a,bA")),
            Dynamic::from(HxString::from("a,bA")),
        ] {
            let s = as_str(&receiver).expect("both carriers expose their text");
            assert_eq!(
                field_get(&receiver, "length")
                    .downcast_ref::<i32>()
                    .copied(),
                Some(4)
            );
            assert_eq!(
                text_of(&call_string_method::<HxString>(s, "toUpperCase", &[])),
                "A,BA"
            );
            assert_eq!(
                text_of(&call_string_method::<String>(s, "toLowerCase", &[])),
                "a,ba"
            );
            assert_eq!(
                text_of(&call_string_method::<String>(s, "toString", &[])),
                "a,bA"
            );
            assert_eq!(
                text_of(&call_string_method::<String>(
                    s,
                    "charAt",
                    &[Dynamic::from(1i32)]
                )),
                ","
            );
            // A Float index is truncated, as on Haxe's interpreter.
            assert_eq!(
                text_of(&call_string_method::<String>(
                    s,
                    "charAt",
                    &[Dynamic::from(2.9f64)]
                )),
                "b"
            );
            let code = call_string_method::<String>(s, "charCodeAt", &[Dynamic::from(1i32)]);
            assert_eq!(code.downcast_ref::<i32>().copied(), Some(44));
            assert!(
                call_string_method::<String>(s, "charCodeAt", &[Dynamic::from(9i32)]).is_null()
            );
            let found =
                call_string_method::<String>(s, "indexOf", &[Dynamic::from(String::from("b"))]);
            assert_eq!(found.downcast_ref::<i32>().copied(), Some(2));
            // A null optional argument counts as omitted.
            let last = call_string_method::<String>(
                s,
                "lastIndexOf",
                &[Dynamic::from(HxString::from("a")), Dynamic::null()],
            );
            assert_eq!(last.downcast_ref::<i32>().copied(), Some(0));
            assert_eq!(
                text_of(&call_string_method::<String>(
                    s,
                    "substr",
                    &[Dynamic::from(1i32), Dynamic::null()]
                )),
                ",bA"
            );
            assert_eq!(
                text_of(&call_string_method::<String>(
                    s,
                    "substring",
                    &[Dynamic::from(3i32), Dynamic::from(1i32)]
                )),
                ",b"
            );
            let parts =
                call_string_method::<HxString>(s, "split", &[Dynamic::from(String::from(","))]);
            assert!(
                parts.downcast_ref::<Array<HxString>>().is_some(),
                "split boxes the profile's string array"
            );
            assert_eq!(
                field_get(&parts, "length").downcast_ref::<i32>().copied(),
                Some(2)
            );
        }
        assert!(as_str(&Dynamic::from(HxString::null())).is_none());
        assert!(as_str(&Dynamic::from(3i32)).is_none());
    }

    #[test]
    fn string_method_with_a_wrong_argument_throws_a_haxe_string() {
        let thrown = crate::exception::catch_unwind(|| {
            call_string_method::<String>("abc", "charAt", &[Dynamic::from(String::from("x"))])
        });
        let error = thrown.expect_err("a String argument in an Int slot throws");
        assert!(error.to_haxe_string().contains("must be an Int"));
    }

    #[test]
    fn dynamic_index_get_on_dynamic_array_works() {
        let a = Array::<Dynamic>::new();
        a.push(Dynamic::from(1i32));
        a.push(Dynamic::from(2i32));
        let d = Dynamic::from(a);
        assert_eq!(
            index_get_i32(&d, 0).downcast_ref::<i32>().unwrap().clone(),
            1
        );
        assert_eq!(
            index_get_i32(&d, 1).downcast_ref::<i32>().unwrap().clone(),
            2
        );
        assert!(index_get_i32(&d, 999).is_null());
        assert!(index_get_i32(&d, -1).is_null());
    }

    #[test]
    fn dynamic_type_id_metadata_roundtrips() {
        let tagged = Dynamic::from_with_type_id(7i32, 0x1234_abcd);
        assert_eq!(tagged.type_id(), Some(0x1234_abcd));
        assert_eq!(tagged.clone().type_id(), Some(0x1234_abcd));

        let plain = Dynamic::from(7i32);
        assert_eq!(plain.type_id(), None);

        let obj = HxRef::new(crate::anon::Anon::new());
        let tagged_ref = Dynamic::from_ref_with_type_id(obj.clone(), 0xabcd_9876);
        assert_eq!(tagged_ref.type_id(), Some(0xabcd_9876));
        assert!(tagged_ref.ptr_usize() != 0);
        assert_eq!(tagged_ref.ptr_usize(), Dynamic::from_ref(obj).ptr_usize());
    }

    /// Stands in for a generated class with a Haxe `toString` that reads a field.
    struct Solo {
        n: i32,
    }

    impl HxObject for Solo {
        fn __hx_to_string(this: &HxCell<Self>) -> String {
            format!("Solo({})", this.borrow().n)
        }
    }

    /// Stands in for a generated base-class trait, which extends `HxToString`.
    trait BaseTrait: Send + Sync + HxToString {}

    impl BaseTrait for HxCell<Solo> {}

    #[test]
    fn class_instance_boxed_with_type_id_prints_its_to_string() {
        let solo = HxRef::new(Solo { n: 1 });
        let boxed = Dynamic::from_ref_with_type_id(solo.clone(), 7);
        assert_eq!(boxed.to_haxe_string(), "Solo(1)");
        // The formatter survives clones and a failed owned downcast.
        assert_eq!(boxed.clone().to_haxe_string(), "Solo(1)");
        let back = boxed.downcast::<String>().expect_err("not a String");
        assert_eq!(format!("{}", back), "Solo(1)");
        // The formatter runs at print time, so it sees later field writes.
        solo.borrow_mut().n = 2;
        assert_eq!(back.to_haxe_string(), "Solo(2)");
        // Untyped boxing keeps the marker.
        assert!(Dynamic::from_ref(solo)
            .to_haxe_string()
            .starts_with("<Dynamic:"));
    }

    #[test]
    fn array_of_arrays_boxed_with_text_prints_its_elements() {
        let inner = Array::from_vec(vec![1, 2]);
        let outer = Array::from_vec(vec![inner, Array::null()]);
        assert_eq!(
            Dynamic::from_ref_with_text(outer).to_haxe_string(),
            "[[1,2],null]"
        );
        assert!(Dynamic::from_ref_with_text(Array::<Array<i32>>::null()).is_null());
    }

    #[test]
    fn null_class_instance_prints_null() {
        let none = HxRef::<Solo>::null();
        let boxed = Dynamic::from_ref_with_type_id(none.clone(), 7);
        assert!(
            boxed.is_null(),
            "a null reference boxes as the Dynamic null (haxe_rust-gs1p)"
        );
        assert_eq!(boxed.to_haxe_string(), "null");
        assert!(Dynamic::from_ref(none).is_null());
        let no_trait: HxDynRef<dyn BaseTrait> = HxDynRef::null();
        assert_eq!(no_trait.__hx_to_string(), "null");
    }

    #[test]
    fn trait_object_dispatches_to_the_run_time_class() {
        let solo = HxRef::new(Solo { n: 3 });
        let base: std::sync::Arc<dyn BaseTrait> = solo.as_arc_opt().unwrap().clone();
        assert_eq!(
            Dynamic::from_ref_with_type_id(base.clone(), 7).to_haxe_string(),
            "Solo(3)"
        );
        let nullable: HxDynRef<dyn BaseTrait> = HxDynRef::new(base);
        assert_eq!(
            Dynamic::from_ref_with_type_id(nullable, 7).to_haxe_string(),
            "Solo(3)"
        );
    }

    /// Stands in for a generated generic class with a base class (haxe_rust-j36d).
    struct Holder<T> {
        _value: T,
    }

    impl<T: Send + Sync> BaseTrait for HxCell<Holder<T>> {}

    impl<T: Send + Sync> HxObject for Holder<T> {
        fn __hx_to_string(_this: &HxCell<Self>) -> String {
            String::from("Holder")
        }

        fn __hx_convert(this: &HxCell<Self>, slot: &mut dyn Any) -> bool
        where
            Self: 'static,
        {
            if let Some(slot) = slot.downcast_mut::<Option<HxRef<Holder<T>>>>() {
                *slot = Some(this.self_ref());
                return true;
            }
            if let Some(slot) = slot.downcast_mut::<Option<std::sync::Arc<dyn BaseTrait>>>() {
                *slot = this
                    .self_ref()
                    .as_arc_opt()
                    .map(|cell| cell.clone() as std::sync::Arc<dyn BaseTrait>);
                return true;
            }
            false
        }
    }

    #[test]
    fn class_instance_converts_between_its_own_types() {
        type Base = std::sync::Arc<dyn BaseTrait>;
        let holder = HxRef::new(Holder { _value: 1i32 });
        let base: Base = holder.as_arc_opt().unwrap().clone();
        let carriers = [
            Dynamic::from_ref_with_type_id(holder.clone(), 7),
            Dynamic::from_ref_with_type_id(base.clone(), 7),
            Dynamic::from_ref_with_type_id(HxDynRef::new(base), 7),
        ];
        for boxed in &carriers {
            let own: HxRef<Holder<i32>> = to_ref(boxed);
            assert!(own.ptr_eq(&holder), "the same object comes back");
            let base: Base = to_ref(boxed);
            assert_eq!(base.__hx_to_string(), "Holder");
            let nullable: HxDynRef<dyn BaseTrait> = to_ref(boxed);
            assert!(!nullable.is_null());
            let mismatch = thrown_text(|| {
                let _: HxRef<Holder<String>> = to_ref(boxed);
            });
            assert_eq!(mismatch, "Cast error: Holder has another type");
        }
        let null = thrown_text(|| {
            let _: Base = to_ref(&Dynamic::null());
        });
        assert_eq!(null, "Null Access");
    }

    /// Stands in for a generated class whose field table covers `n` (haxe_rust-6tyc).
    struct Counter {
        n: i32,
    }

    impl HxObject for Counter {
        fn __hx_to_string(_this: &HxCell<Self>) -> String {
            String::from("Counter")
        }

        fn __hx_field_get(this: &HxCell<Self>, name: &str) -> Option<Dynamic> {
            match name {
                "n" => Some(Dynamic::from(this.borrow().n)),
                _ => None,
            }
        }

        fn __hx_field_set(
            this: &HxCell<Self>,
            name: &str,
            value: &Dynamic,
        ) -> Result<bool, String> {
            match name {
                "n" => match value.downcast_ref::<i32>() {
                    Some(v) => {
                        this.borrow_mut().n = *v;
                        Ok(true)
                    }
                    None => Err(String::from("not an Int")),
                },
                _ => Ok(false),
            }
        }
    }

    impl BaseTrait for HxCell<Counter> {}

    fn thrown_text(run: impl FnOnce()) -> String {
        match crate::exception::catch_unwind(run) {
            Ok(()) => panic!("expected a Haxe exception"),
            Err(thrown) => thrown.to_haxe_string(),
        }
    }

    #[test]
    fn class_instance_fields_read_and_write_through_every_carrier() {
        let counter = HxRef::new(Counter { n: 1 });
        let base: std::sync::Arc<dyn BaseTrait> = counter.as_arc_opt().unwrap().clone();
        let carriers = [
            Dynamic::from_ref_with_type_id(counter.clone(), 7),
            Dynamic::from_ref_with_type_id(base.clone(), 7),
            Dynamic::from_ref_with_type_id(HxDynRef::new(base), 7),
        ];
        for (i, boxed) in carriers.iter().enumerate() {
            field_set(boxed, "n", Dynamic::from(10 + i as i32));
            assert_eq!(counter.borrow().n, 10 + i as i32);
            assert_eq!(
                field_get(boxed, "n").downcast_ref::<i32>(),
                Some(&(10 + i as i32))
            );
            assert_eq!(
                field_get(&boxed.clone(), "n").downcast_ref::<i32>(),
                Some(&(10 + i as i32))
            );
            assert!(field_has(boxed, "n"));
            assert!(!field_has(boxed, "missing"));
            assert!(field_get(boxed, "missing").is_null());
        }
        // The operations survive a failed owned downcast.
        let back = carriers[0]
            .clone()
            .downcast::<String>()
            .expect_err("not a String");
        assert_eq!(field_get(&back, "n").downcast_ref::<i32>(), Some(&12));
    }

    #[test]
    fn class_instance_field_errors_are_haxe_exceptions() {
        let boxed = Dynamic::from_ref_with_type_id(HxRef::new(Counter { n: 1 }), 7);
        let wrong = boxed.clone();
        assert_eq!(
            thrown_text(move || field_set(&wrong, "n", Dynamic::from(1.5f64))),
            "not an Int"
        );
        let unknown = boxed.clone();
        assert!(
            thrown_text(move || field_set(&unknown, "missing", Dynamic::from(1i32)))
                .contains("missing")
        );
        // A null reference and untyped boxing have no fields.
        let none = Dynamic::from_ref_with_type_id(HxRef::<Counter>::null(), 7);
        assert!(field_get(&none, "n").is_null());
        assert!(field_get(&Dynamic::from_ref(HxRef::new(Counter { n: 1 })), "n").is_null());
        assert!(field_get(&Dynamic::null(), "n").is_null());
    }

    #[test]
    fn dynamic_array_prints_its_elements() {
        let values = Array::<Dynamic>::new();
        values.push(Dynamic::from_ref_with_type_id(HxRef::new(Solo { n: 1 }), 7));
        values.push(Dynamic::from(1i32));
        values.push(Dynamic::from(crate::string::HxString::from("x")));
        values.push(Dynamic::from(1.5f64));
        values.push(Dynamic::from(true));
        values.push(Dynamic::null());
        let inner = Array::<Dynamic>::new();
        inner.push(Dynamic::from(4i32));
        values.push(Dynamic::from_ref(inner));
        assert_eq!(
            Dynamic::from_ref(values).to_haxe_string(),
            "[Solo(1),1,x,1.5,true,null,[4]]"
        );
        assert_eq!(
            Dynamic::from_ref(Array::<Dynamic>::null()).to_haxe_string(),
            "null"
        );
    }

    #[test]
    fn element_to_string_may_change_its_own_array() {
        // A `toString` that changes the array holding the object must not wait for the array's lock.
        struct Grower {
            owner: Array<Dynamic>,
        }
        impl HxObject for Grower {
            fn __hx_to_string(this: &HxCell<Self>) -> String {
                let owner = this.borrow().owner.clone();
                owner.push(Dynamic::from(0i32));
                format!("len={}", owner.len())
            }
        }
        let values = Array::<Dynamic>::new();
        values.push(Dynamic::from_ref_with_type_id(
            HxRef::new(Grower {
                owner: values.clone(),
            }),
            9,
        ));
        assert_eq!(
            Dynamic::from_ref(values.clone()).to_haxe_string(),
            "[len=2]"
        );
        assert_eq!(values.len(), 2);
        // `join` and `toString` on the array itself also format without holding its lock.
        assert_eq!(values.join(","), "len=3,0");
    }

    #[test]
    fn native_int64_values_print_and_compare_as_numbers() {
        // haxe_rust-88cu: a boxed `haxe.Int64` is a value, as on Haxe's JVM target.
        let big = Dynamic::from(4_294_967_298i64);
        assert_eq!(big.to_haxe_string(), "4294967298");
        assert!(eq(&big, &Dynamic::from(4_294_967_298i64)));
        assert!(eq(&Dynamic::from(5i64), &Dynamic::from(5i32)));
        assert!(eq(&Dynamic::from(5i32), &Dynamic::from(5i64)));
        assert!(!eq(&Dynamic::from(4_294_967_301i64), &Dynamic::from(5i32)));
        let values = Array::<i64>::new();
        values.push(1);
        values.push(4_294_967_298);
        assert_eq!(Dynamic::from_ref(values).to_haxe_string(), "[1,4294967298]");
        assert_eq!(Dynamic::from(Some(7i64)).to_haxe_string(), "7");
        assert_eq!(Dynamic::from(None::<i64>).to_haxe_string(), "null");
    }

    #[test]
    fn anonymous_and_dynamic_objects_print_their_fields() {
        let anon = HxRef::new(crate::anon::Anon::new());
        anon.borrow_mut().set_dyn(
            "a",
            Dynamic::from_ref_with_type_id(HxRef::new(Solo { n: 1 }), 7),
        );
        assert_eq!(
            Dynamic::from_ref(anon.clone()).to_haxe_string(),
            "{a: Solo(1)}"
        );
        anon.borrow_mut().set_dyn("b", Dynamic::from(2i32));
        assert_eq!(
            Dynamic::from_ref(anon).to_haxe_string(),
            "{a: Solo(1), b: 2}"
        );
        assert_eq!(
            Dynamic::from_ref(HxRef::new(crate::anon::Anon::new())).to_haxe_string(),
            "{}"
        );

        let row = HxRef::new(crate::anon::Anon::new());
        crate::anon::anon_set(&row, "id", Dynamic::from(5i32));
        assert_eq!(Dynamic::from_ref(row).to_haxe_string(), "{id: 5}");
        assert_eq!(
            Dynamic::from_ref(HxRef::<crate::anon::Anon>::null()).to_haxe_string(),
            "null"
        );
    }
}
