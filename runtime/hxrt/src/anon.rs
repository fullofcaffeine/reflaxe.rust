use crate::array::Array;
use crate::cell::HxRef;
use crate::dynamic::{throw_text, Dynamic};
use crate::string::HxString;
use std::any::Any;
use std::collections::BTreeMap;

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
    /// The class instance that this record is a view of (haxe_rust-xd1s).
    ///
    /// `var view:{value:Int} = object` is the object itself in Haxe: a write through `view` is visible in
    /// `object`, and the other way round. Only the object's own class knows where its fields are, so a field
    /// that `fields` does not hold is read and written through the object. The compiler puts the methods,
    /// adapted to the record's function types, into `fields`.
    object: Option<Box<Dynamic>>,
}

impl Anon {
    #[inline]
    pub fn new() -> Self {
        Self::default()
    }

    /// A record that reads and writes the fields of the class instance `object`. Null stays null.
    pub fn view(object: Dynamic) -> HxRef<Anon> {
        if object.is_null() {
            return HxRef::null();
        }
        HxRef::new(Self {
            fields: BTreeMap::new(),
            object: Some(Box::new(object)),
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
        self.object.as_deref()
    }

    /// Gives `read` the value stored as `key`, or nothing when there is no such field.
    #[inline]
    fn read<R>(&self, key: &str, read: impl FnOnce(Option<&Dynamic>) -> R) -> R {
        match (self.fields.get(key), &self.object) {
            (None, Some(object)) => read(crate::dynamic::object_field(object, key).as_ref()),
            (stored, _) => read(stored),
        }
    }

    #[inline]
    fn write(&mut self, key: &str, value: Dynamic) {
        match &self.object {
            Some(object) => crate::dynamic::field_set(object, key, value),
            None => {
                self.fields.insert(key.to_string(), value);
            }
        }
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
            let v = stored.unwrap_or_else(|| missing_field(key));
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
            let v = stored.unwrap_or_else(|| missing_field(key));
            if v.is_null() {
                return T::hx_null();
            }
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
/// - Mirrors `dyn_object_len` so the JSON fast path can treat `Anon` and `DynObject` uniformly.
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
    } else {
        String::from("another type of value")
    };
    throw_text(format!("Record field `{key}` holds {stored}"))
}

#[cold]
fn missing_field(key: &str) -> ! {
    throw_text(format!("Record field `{key}` is missing"))
}

/// The two cases in which untyped code may store another Rust type than the field's own: an `Int` in a
/// `Float` field, and null in a text field (haxe_rust-y8as).
#[cold]
fn converted<T: Any + Clone>(stored: &Dynamic) -> Option<T> {
    if let Some(number) = stored.downcast_ref::<i32>() {
        return (&f64::from(*number) as &dyn Any)
            .downcast_ref::<T>()
            .cloned();
    }
    if stored.is_null() {
        return (&HxString::null() as &dyn Any).downcast_ref::<T>().cloned();
    }
    None
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dynamic::from_ref;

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
