use crate::array::Array;
use crate::cell::HxRef;
use crate::dynamic::{throw_text, Dynamic};
use crate::hxref::HxRefLike;
use crate::string::HxString;
use std::any::Any;
use std::cell::RefCell;
use std::collections::BTreeMap;
use std::sync::Mutex;

/// `hxrt::anon::Anon`
///
/// Runtime representation for Haxe anonymous objects / structural records.
///
/// Why
/// - Haxe anonymous objects (record literals) are mutable reference values:
///   - assignment aliases: `var b = a; b.x = 1` mutates `a`
///   - passing aliases
/// - Rust has no native structural record type, so we need a small runtime container.
///
/// What
/// - A string-keyed map from field name to `Dynamic`.
/// - Intended for compiler-generated code only (not a public ergonomic API).
///
/// How
/// - The compiler lowers object literals into a `HxRef<Anon>` (a shared, interior-mutable reference).
/// - Generated field writes arrive through `set_dyn` after the compiler has explicitly converted the
///   source value to `Dynamic`; typed reads use `get::<T>` and Dynamic reads use `get_dyn`.
/// - For v1 stdlib parity, we also support runtime string keys (Reflect/JSON use-cases).
#[derive(Clone, Debug, Default)]
pub struct Anon {
    fields: BTreeMap<String, Dynamic>,
    origin: Origin,
}

/// Where a record comes from, when that changes how its fields are read.
#[derive(Clone, Debug, Default)]
enum Origin {
    /// Haxe code made the record.
    #[default]
    Plain,
    /// The record is a view of a class instance (haxe_rust-xd1s).
    ///
    /// `var view:{value:Int} = object` is the object itself in Haxe: a write through `view` is visible in
    /// `object`, and the other way round. Only the object's own class knows where its fields are, so a field
    /// that `fields` does not hold is read and written through the object. The compiler puts the methods,
    /// adapted to the record's function types, into `fields`.
    View(Box<Dynamic>),
    /// Runtime code that knows no types made the record, such as `haxe.Json.parse` or a database row.
    Untyped(Box<Conversions>),
}

/// The record types whose fields were converted ([`convert_record`]).
#[derive(Clone, Debug, Default)]
struct Conversions {
    shapes: Vec<u32>,
}

/// Gives the untyped record `record` the array fields of the record type `shape`.
///
/// Why
/// - `var item:{tags:Array<String>} = haxe.Json.parse(text)` gives a type to a record that the parser
///   made. Its array holds `Dynamic` elements, but typed code reads an `Array<String>`.
///
/// What
/// - Replaces such arrays in the record, so every user of the record shares the typed array afterwards.
/// - Leaves everything else alone: a record that Haxe code made, because its own type reads the array as it
///   is; an array that other code holds too, because the two would stop being the same array; and a value
///   that does not fit. Reading such a field with the new type throws a Haxe exception.
///
/// How
/// - `convert` calls [`convert_field`] for each field whose stored form can differ.
/// - The record remembers its types, which makes the next use cheap. One thread converts at a time, and a
///   record in progress is not entered again, so a record that contains itself ends the walk.
pub fn convert_record(record: &HxRef<Anon>, shape: u32, convert: impl FnOnce()) {
    static ONE_THREAD: Mutex<()> = Mutex::new(());
    thread_local!(static ACTIVE: RefCell<Vec<(usize, u32)>> = const { RefCell::new(Vec::new()) });
    struct Leave;
    impl Drop for Leave {
        fn drop(&mut self) {
            ACTIVE.with_borrow_mut(|active| active.pop());
        }
    }

    let is_done = || match &record.borrow().origin {
        Origin::Untyped(known) => known.shapes.contains(&shape),
        _ => true,
    };
    if record.is_null() || is_done() {
        return;
    }
    let step = (record.ptr_usize(), shape);
    let (outermost, active) =
        ACTIVE.with_borrow(|active| (active.is_empty(), active.contains(&step)));
    if active {
        return;
    }
    let _guard = outermost.then(|| ONE_THREAD.lock().unwrap_or_else(|e| e.into_inner()));
    if is_done() {
        return;
    }
    ACTIVE.with_borrow_mut(|active| active.push(step));
    let _leave = Leave;
    convert();
    if let Origin::Untyped(known) = &mut record.borrow_mut().origin {
        known.shapes.push(shape);
    }
}

/// Converts the array or record stored as `key` (see [`convert_record`]).
pub fn convert_field(record: &HxRef<Anon>, key: &str, convert: fn(&Dynamic) -> Dynamic) {
    let stored = {
        let record = record.borrow();
        match record.fields.get(key) {
            Some(stored) if !stored.is_null() && !is_shared_array(stored) => stored.clone(),
            _ => return,
        }
    };
    // A value that does not fit stays as it is, and the read of the field reports it.
    if let Ok(value) = crate::exception::catch_unwind(|| convert(&stored)) {
        record.borrow_mut().fields.insert(key.to_string(), value);
    }
}

/// Whether other code holds this untyped array too.
fn is_shared_array(value: &Dynamic) -> bool {
    value
        .downcast_ref::<Array<Dynamic>>()
        .is_some_and(|array| array.is_shared())
}

impl Anon {
    #[inline]
    pub fn new() -> Self {
        Self::default()
    }

    /// An empty record for runtime code that knows no types ([`convert_record`]).
    pub fn untyped() -> Self {
        Self {
            fields: BTreeMap::new(),
            origin: Origin::Untyped(Box::default()),
        }
    }

    /// A record that reads and writes the fields of the class instance `object`. Null stays null.
    pub fn view(object: Dynamic) -> HxRef<Anon> {
        if object.is_null() {
            return HxRef::null();
        }
        HxRef::new(Self {
            fields: BTreeMap::new(),
            origin: Origin::View(Box::new(object)),
        })
    }

    /// Adds a method of the viewed object, adapted to the record's function type.
    pub fn set_method<T>(&mut self, key: &str, method: T)
    where
        T: Any + Clone + Send + Sync + 'static,
    {
        self.fields.insert(key.to_string(), Dynamic::from(method));
    }

    /// The class instance that this record is a view of.
    #[inline]
    pub fn viewed(&self) -> Option<&Dynamic> {
        match &self.origin {
            Origin::View(object) => Some(object),
            _ => None,
        }
    }

    /// Gives `read` the value stored as `key`, or nothing when there is no such field.
    #[inline]
    fn read<R>(&self, key: &str, read: impl FnOnce(Option<&Dynamic>) -> R) -> R {
        match (self.fields.get(key), &self.origin) {
            (None, Origin::View(object)) => {
                read(crate::dynamic::object_field(object, key).as_ref())
            }
            (stored, _) => read(stored),
        }
    }

    #[inline]
    fn write(&mut self, key: &str, value: Dynamic) {
        if let Origin::View(object) = &self.origin {
            return crate::dynamic::field_set(object, key, value);
        }
        if let Origin::Untyped(known) = &mut self.origin {
            known.shapes.clear();
        }
        self.fields.insert(key.to_string(), value);
    }

    /// Stores a concrete value for runtime-internal callers that do not originate at a Haxe source
    /// boundary. Generated Haxe field writes use `set_dyn` so the compiler can validate and report the
    /// exact conversion before Rust is emitted.
    ///
    /// A `Dynamic` is the field's payload already and is stored as it is, also when the caller is generic
    /// and its type parameter happens to be `Dynamic` (haxe_rust-yurk). `get` reads it back the same way.
    /// Rust resolves both checks when it compiles each type.
    #[inline]
    pub fn set<T>(&mut self, key: &str, value: T)
    where
        T: Any + Clone + Send + Sync + 'static,
    {
        let payload = match (&value as &dyn Any).downcast_ref::<Dynamic>() {
            Some(payload) => payload.clone(),
            None => Dynamic::from(value),
        };
        self.write(key, payload);
    }

    #[inline]
    pub fn get<T>(&self, key: &str) -> T
    where
        T: Any + Clone + Send + Sync + 'static,
    {
        self.read(key, |stored| {
            let Some(v) = stored else {
                return converted(&Dynamic::null()).unwrap_or_else(|| missing_field(key));
            };
            if let Some(payload) = (v as &dyn Any).downcast_ref::<T>() {
                return payload.clone();
            }
            match v.downcast_ref::<T>() {
                Some(value) => value.clone(),
                None => converted(v).unwrap_or_else(|| wrong_type(key, v)),
            }
        })
    }

    /// Reads a field that holds a reference: a class, interface, array, record or function value.
    ///
    /// A null reference is stored as the `Dynamic` null (haxe_rust-gs1p), so it reads back as the
    /// typed null instead of failing the downcast that `get` makes.
    #[inline]
    pub fn get_ref<T>(&self, key: &str) -> T
    where
        T: crate::hxref::HxNullRef + Any + Clone + Send + Sync + 'static,
    {
        self.read(key, |stored| {
            // Untyped code can leave a field out, and Haxe then reads null.
            let Some(v) = stored.filter(|v| !v.is_null()) else {
                return T::hx_null();
            };
            if let Some(value) = v.downcast_ref::<T>() {
                return value.clone();
            }
            T::hx_from_other_form(v).unwrap_or_else(|| wrong_type(key, v))
        })
    }

    /// Reads a field that may be null and whose Rust type is an `Option`, such as `?color:Color`.
    ///
    /// Haxe lets one object be `{color:Color}` in one place and `{?color:Color}` in another, so a value is
    /// stored bare and null as the `Dynamic` null, whichever type wrote it (haxe_rust-y8as). A missing field
    /// is null. Runtime code that stores a generic value may have stored the `Option` itself.
    #[inline]
    pub fn get_option<T>(&self, key: &str) -> Option<T>
    where
        T: Any + Clone + Send + Sync + 'static,
    {
        self.read(key, |stored| {
            let v = stored?;
            if v.is_null() {
                return None;
            }
            if let Some(value) = v.downcast_ref::<T>() {
                return Some(value.clone());
            }
            match v.downcast_ref::<Option<T>>() {
                Some(value) => value.clone(),
                None => Some(converted(v).unwrap_or_else(|| wrong_type(key, v))),
            }
        })
    }

    /// Stores a value that may be null in the form that `get_option` describes.
    #[inline]
    pub fn set_option<T>(&mut self, key: &str, value: Option<T>)
    where
        T: Any + Clone + Send + Sync + 'static,
    {
        match value {
            Some(value) => self.set(key, value),
            None => self.set_dyn(key, Dynamic::null()),
        }
    }

    #[inline]
    pub fn get_dyn(&self, key: &str) -> Dynamic {
        self.read(key, |stored| stored.cloned().unwrap_or_else(Dynamic::null))
    }

    /// Stores an already-converted field payload.
    ///
    /// Generated code owns the conversion so borrowed values become owned before storage and typed
    /// fields retain the exact carrier that `get<T>` will request, such as `Option<bool>`.
    #[inline]
    pub fn set_dyn(&mut self, key: &str, value: Dynamic) {
        self.write(key, value);
    }

    #[inline]
    pub fn has_key(&self, key: &str) -> bool {
        self.read(key, |stored| stored.is_some())
    }

    /// Removes the field `key`: whether it was there.
    pub fn remove(&mut self, key: &str) -> bool {
        self.fields.remove(key).is_some()
    }

    #[inline]
    pub fn keys(&self) -> Array<String> {
        Array::from_vec(self.fields.keys().cloned().collect())
    }
}

/// `{a: 1}`, as Haxe prints an anonymous object.
///
/// The fields are copied out first, so a field's `toString` runs without this object's lock held.
/// The order is the runtime map order (sorted by name); Haxe's interpreter keeps declaration order, so
/// objects with several fields can print their fields in a different order.
impl crate::dynamic::HxObject for Anon {
    fn __hx_to_string(this: &crate::cell::HxCell<Self>) -> String {
        let entries: Vec<(String, Dynamic)> = this
            .borrow()
            .fields
            .iter()
            .map(|(k, v)| (k.clone(), v.clone()))
            .collect();
        crate::dynamic::object_fields_to_haxe_string(entries)
    }

    fn __hx_text(this: &crate::cell::HxCell<Self>) -> String {
        Self::__hx_to_string(this)
    }
}

#[inline]
pub fn anon_get(obj: &HxRef<Anon>, key: &str) -> Dynamic {
    obj.borrow().get_dyn(key)
}

#[inline]
pub fn anon_set(obj: &HxRef<Anon>, key: &str, value: Dynamic) {
    obj.borrow_mut().set_dyn(key, value)
}

#[inline]
pub fn anon_has(obj: &HxRef<Anon>, key: &str) -> bool {
    obj.borrow().has_key(key)
}

#[inline]
pub fn anon_keys(obj: &HxRef<Anon>) -> Array<String> {
    obj.borrow().keys()
}

/// Return the current field count for an anonymous-object runtime value.
///
/// Why
/// - JSON serialization wants an accurate map-length hint without first cloning all entries.
///
/// What
/// - Reads the `Anon` field count under a short-lived borrow.
///
/// How
/// - Holds the read borrow only for the count.
#[inline]
pub fn anon_len(obj: &HxRef<Anon>) -> usize {
    obj.borrow().fields.len()
}

/// Visit anonymous-object entries under a single read borrow.
///
/// Why
/// - The JSON fast path should serialize anonymous-object fields directly rather than cloning an
///   owned `(String, Dynamic)` list first.
///
/// What
/// - A narrow traversal helper for serialization-style runtime walks.
///
/// How
/// - Holds one read borrow while invoking the callback with borrowed key/value views.
/// - Returns `Result` so serializer callbacks can propagate failures without an intermediate buffer.
#[inline]
pub fn anon_try_for_each_entry<E, F>(obj: &HxRef<Anon>, mut f: F) -> Result<(), E>
where
    F: FnMut(&str, &Dynamic) -> Result<(), E>,
{
    let borrow = obj.borrow();
    for (key, value) in borrow.fields.iter() {
        f(key.as_str(), value)?;
    }
    Ok(())
}

/// Return a cloned list of `(key, value)` entries for an `Anon` object.
///
/// This is intentionally cloning: `Anon` is stored behind interior mutability, and callers
/// (JSON, reflection helpers) should not hold borrows across arbitrary code.
#[inline]
pub fn anon_entries(obj: &HxRef<Anon>) -> Vec<(String, Dynamic)> {
    obj.borrow()
        .fields
        .iter()
        .map(|(k, v)| (k.clone(), v.clone()))
        .collect()
}

/// Refuses a typed read with a Haxe exception, which `catch` receives like any other (haxe_rust-r1wq).
///
/// Untyped code can store any value in a record field or leave a field out, so this is an ordinary error
/// of the Haxe program and not a broken runtime rule that should end the process.
///
/// Only plain values are shown. The caller still holds the record's read lock, and the `toString` of an
/// object is user code that may write the same record and would then wait forever.
#[cold]
fn wrong_type(key: &str, stored: &Dynamic) -> ! {
    let plain = stored.downcast_ref::<HxString>().is_some()
        || stored.downcast_ref::<String>().is_some()
        || stored.downcast_ref::<i32>().is_some()
        || stored.downcast_ref::<f64>().is_some()
        || stored.downcast_ref::<bool>().is_some();
    let stored = if stored.is_null() {
        String::from("null")
    } else if plain {
        format!("another type of value: {}", stored.to_haxe_string())
    } else if crate::dynamic::is_array(stored) {
        String::from("an array of another element type")
    } else {
        String::from("another type of value")
    };
    throw_text(format!("Record field `{key}` holds {stored}"))
}

#[cold]
fn missing_field(key: &str) -> ! {
    throw_text(format!("Record field `{key}` is missing"))
}

/// The cases in which untyped code may store another Rust type than the field's own:
/// - an `Int` in a `Float` field, and null in a text field (haxe_rust-y8as);
/// - the text of a parsed JSON value, which is a `String` where portable code reads an `HxString`;
/// - a number or `Bool` read as text. Haxe infers `String` for `n` in `rows[0].n + " items"` on an untyped
///   `rows`, whatever the field holds, and prints the value.
#[cold]
pub(crate) fn converted<T: Any + Clone>(stored: &Dynamic) -> Option<T> {
    fn as_type<S: Any, T: Any + Clone>(value: S) -> Option<T> {
        (&value as &dyn Any).downcast_ref::<T>().cloned()
    }
    if stored.is_null() {
        return as_type(HxString::null());
    }
    if let Some(whole) = stored.downcast_ref::<f64>().filter(|n| n.fract() == 0.0) {
        // `{"n":1.0}` read as an `Int`.
        if let Some(int) = as_type(*whole as i32).filter(|_| f64::from(*whole as i32) == *whole) {
            return Some(int);
        }
    }
    let number = stored.downcast_ref::<i32>();
    if let Some(float) = number.and_then(|n| as_type(f64::from(*n))) {
        return Some(float);
    }
    let printable = number.is_some()
        || stored.downcast_ref::<f64>().is_some()
        || stored.downcast_ref::<bool>().is_some()
        || crate::dynamic::as_str(stored).is_some();
    if !printable {
        return None;
    }
    let text = stored.to_haxe_string();
    as_type(HxString::from(text.as_str())).or_else(|| as_type(text))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dynamic::from_ref;

    fn texts(record: &HxRef<Anon>) -> Array<String> {
        record.borrow().get_ref("tags")
    }

    fn read_texts(value: &Dynamic) -> Dynamic {
        from_ref(crate::dynamic::to_array::<String>(value, |item| {
            crate::dynamic::as_str(&item)
                .unwrap_or_else(|| throw_text(String::from("not text")))
                .to_string()
        }))
    }

    fn convert(record: &HxRef<Anon>) {
        convert_record(record, 1, || convert_field(record, "tags", read_texts));
    }

    fn untyped_tags(record: Anon, item: Dynamic) -> (HxRef<Anon>, Array<Dynamic>) {
        let tags = Array::from_vec(vec![item]);
        let record = HxRef::new(record);
        record.borrow_mut().set_dyn("tags", from_ref(tags.clone()));
        (record, tags)
    }

    #[test]
    fn an_untyped_record_gets_typed_arrays_that_all_its_users_share() {
        let (record, tags) = untyped_tags(Anon::untyped(), Dynamic::from(String::from("a")));
        drop(tags);
        convert(&record);
        texts(&record).push(String::from("b"));
        convert(&record);
        assert_eq!(texts(&record).len(), 2);
    }

    #[test]
    fn an_array_that_must_stay_as_it_is_is_not_converted() {
        let text = || Dynamic::from(String::from("a"));
        // Haxe code made the record, so its own type reads the untyped array.
        let (made, tags) = untyped_tags(Anon::new(), text());
        drop(tags);
        // Other code holds the array.
        let (held, _tags) = untyped_tags(Anon::untyped(), text());
        // An element does not fit.
        let (wrong, tags) = untyped_tags(Anon::untyped(), Dynamic::from(true));
        drop(tags);
        for record in [made, held, wrong] {
            convert(&record);
            assert_eq!(record.borrow().get_ref::<Array<Dynamic>>("tags").len(), 1);
            assert_eq!(
                refused(|| {
                    let _ = texts(&record);
                }),
                "Record field `tags` holds an array of another element type"
            );
        }
    }

    #[test]
    fn a_null_reference_field_reads_back_as_null() {
        let mut record = Anon::new();
        record.set_dyn("items", from_ref(Array::<i32>::null()));
        record.set_dyn("other", from_ref(HxRef::<i32>::null()));
        record.set_dyn("present", from_ref(Array::from_vec(vec![1, 2])));
        assert!(record.get_dyn("items").is_null());
        assert!(record.get_ref::<Array<i32>>("items").is_null());
        assert!(record.get_ref::<HxRef<i32>>("other").is_null());
        assert_eq!(record.get_ref::<Array<i32>>("present").len(), 2);
    }

    fn refused(read: impl FnOnce()) -> String {
        match crate::exception::catch_unwind(read) {
            Ok(()) => panic!("expected a Haxe exception"),
            Err(thrown) => thrown.to_haxe_string(),
        }
    }

    #[test]
    fn a_read_as_another_type_throws_a_haxe_exception() {
        let mut record = Anon::new();
        record.set("text", HxString::from("many"));
        record.set_dyn("none", Dynamic::null());
        let wrong = "Record field `text` holds another type of value: many";
        assert_eq!(
            refused(|| {
                let _ = record.get::<i32>("text");
            }),
            wrong
        );
        assert_eq!(
            refused(|| {
                let _ = record.get_option::<i32>("text");
            }),
            wrong
        );
        assert_eq!(
            refused(|| {
                let _ = record.get_ref::<HxRef<i32>>("text");
            }),
            wrong
        );
        assert_eq!(
            refused(|| {
                let _ = record.get::<i32>("none");
            }),
            "Record field `none` holds null"
        );
        assert_eq!(
            refused(|| {
                let _ = record.get::<i32>("missing");
            }),
            "Record field `missing` is missing"
        );
        assert_eq!(record.get::<HxString>("text").as_str(), "many");
    }

    #[test]
    fn a_nullable_value_field_reads_back_in_either_form() {
        let mut record = Anon::new();
        record.set("bare", 3_i32);
        record.set("option", Some(4_i32));
        record.set_option("some", Some(5_i32));
        record.set_option("none", None::<i32>);
        assert_eq!(record.get_option::<i32>("bare"), Some(3));
        assert_eq!(record.get_option::<i32>("option"), Some(4));
        assert_eq!(record.get::<i32>("some"), 5);
        assert!(record.get_dyn("none").is_null());
        assert_eq!(record.get_option::<i32>("none"), None);
        assert_eq!(record.get_option::<i32>("missing"), None);
        assert_eq!(record.get_option::<f64>("bare"), Some(3.0));
        assert_eq!(record.get::<f64>("bare"), 3.0);
        assert!(record.get::<HxString>("none").is_null());
    }

    #[test]
    fn a_required_trait_object_field_reads_back_as_nullable() {
        use crate::cell::{HxDynRef, HxRc};
        let mut record = Anon::new();
        let shown: HxRc<dyn std::fmt::Debug + Send + Sync> = HxRc::new(7_i32);
        record.set_dyn("shape", from_ref(shown.clone()));
        let read = record.get_ref::<HxDynRef<dyn std::fmt::Debug + Send + Sync>>("shape");
        assert!(read
            .as_arc_opt()
            .is_some_and(|inner| HxRc::ptr_eq(inner, &shown)));
    }
}
