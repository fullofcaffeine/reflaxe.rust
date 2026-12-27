use crate::anon::Anon;
use crate::array::Array;
use crate::cell::{HxDynRef, HxRef};
use crate::dynamic::Dynamic;
use crate::hxref::{HxNullRef, HxRefLike};
use std::any::Any;
use std::fmt;
use std::iter::Peekable;
use std::sync::atomic::{AtomicUsize, Ordering};

/// Builds the Haxe anonymous `{ key, value }` record yielded by key-value iterators.
///
/// Why
/// - Haxe key-value iterator items are ordinary anonymous objects, not nominal value tuples.
/// - They must preserve shared mutation, aliasing, and reference equality after crossing native
///   map helper boundaries.
///
/// What
/// - Returns the same `HxRef<Anon>` representation used by compiler-lowered record literals.
///
/// How
/// - Stores the two typed values through the existing anonymous-object boundary and introduces no
///   second iterator-specific object model.
pub fn key_value<K, V>(key: K, value: V) -> HxRef<Anon>
where
    K: Any + Clone + Send + Sync + 'static,
    V: Any + Clone + Send + Sync + 'static,
{
    let mut record = Anon::new();
    record.set("key", key);
    record.set("value", value);
    HxRef::new(record)
}

/// `hxrt::iter::Iter<T>`
///
/// A small "Haxe-style iterator" adapter.
///
/// Why
/// - Haxe's `Iterator<T>` is defined by the presence of `hasNext()` / `next()`.
/// - The Rust backend often produces Rust-native iterators, but some stdlib helpers
///   (and some user code) still call the manual iterator protocol.
///
/// What
/// - Owns the fast vector iterator, a position in a shared array, or a pair of lazy protocol callbacks.
/// - Exposes `has_next()` / `next()` as `&self` methods using shared interior mutability.
///
/// How
/// - `from_vec` retains the unboxed `Vec<T>::IntoIter` fast path used by ordinary generated code.
/// - `from_callbacks` is reserved for compiler-generated bridges from nominal Haxe iterator objects
///   whose values cannot be materialized eagerly without changing runtime semantics.
/// - Clones share one `IterState<T>`, preserving Haxe cursor aliasing in both representations.
#[derive(Debug)]
pub struct Iter<T> {
    iter: HxRef<IterState<T>>,
}

enum IterState<T> {
    Values(Peekable<std::vec::IntoIter<T>>),
    /// `array.iterator()`: each step reads the array as it is then. `read` is `Array::get` for this `T`; only
    /// the function that makes the iterator knows that `T` can be copied.
    Elements {
        array: Array<T>,
        position: usize,
        read: fn(&Array<T>, usize) -> Option<T>,
    },
    Callbacks {
        /// The identity of the record that this iterator stands for, or 0.
        source: usize,
        has_next: Box<dyn Fn() -> bool + Send + Sync>,
        next: Box<dyn Fn() -> T + Send + Sync>,
    },
}

impl<T> fmt::Debug for IterState<T>
where
    T: fmt::Debug,
{
    fn fmt(&self, formatter: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Values(values) => formatter.debug_tuple("Values").field(values).finish(),
            Self::Elements { position, .. } => {
                formatter.debug_tuple("Elements").field(position).finish()
            }
            Self::Callbacks { .. } => formatter.write_str("Callbacks(..)"),
        }
    }
}

impl<T> Clone for Iter<T> {
    fn clone(&self) -> Self {
        Self {
            iter: self.iter.clone(),
        }
    }
}

/// The null iterator, which a field holds until the constructor gives it a value.
impl<T> Default for Iter<T> {
    fn default() -> Self {
        Self {
            iter: HxRef::null(),
        }
    }
}

/// `==` tells whether both are the same iterator, as for any Haxe object. Two iterators made from one record
/// are that record.
impl<T> PartialEq for Iter<T> {
    fn eq(&self, other: &Self) -> bool {
        self.ptr_usize() == other.ptr_usize()
    }
}

impl<T> HxRefLike for Iter<T> {
    fn ptr_usize(&self) -> usize {
        if self.iter.is_null() {
            return 0;
        }
        match &*self.iter.borrow_again() {
            IterState::Callbacks { source, .. } if *source != 0 => *source,
            _ => self.iter.ptr_usize(),
        }
    }
}

impl<T: 'static> HxNullRef for Iter<T> {
    fn hx_null() -> Self {
        Self::default()
    }

    /// Untyped code can hold a record `{hasNext: ..., next: ...}` where typed code expects an iterator.
    fn hx_from_other_form(value: &Dynamic) -> Option<Self> {
        value
            .downcast_ref::<HxRef<Anon>>()
            .cloned()
            .map(Self::from_record)
    }
}

pub struct IntoIter<T> {
    inner: Iter<T>,
}

impl<T> Iterator for IntoIter<T> {
    type Item = T;

    fn next(&mut self) -> Option<Self::Item> {
        self.inner.step()
    }
}

impl<T> IntoIterator for Iter<T> {
    type Item = T;
    type IntoIter = IntoIter<T>;

    fn into_iter(self) -> Self::IntoIter {
        IntoIter { inner: self }
    }
}

impl<T> IntoIterator for &Iter<T> {
    type Item = T;
    type IntoIter = IntoIter<T>;

    fn into_iter(self) -> Self::IntoIter {
        IntoIter {
            inner: self.clone(),
        }
    }
}

impl<T> Iter<T> {
    pub fn from_vec(vec: Vec<T>) -> Self {
        Self {
            iter: HxRef::new(IterState::Values(vec.into_iter().peekable())),
        }
    }

    /// `array.iterator()`. As in Haxe, it sees elements that are changed or added while it runs, and it copies
    /// no other element than the one it gives.
    pub fn from_array(array: Array<T>) -> Self
    where
        T: Clone,
    {
        // Haxe reads the array when it makes the iterator, so a null array fails here and not at `hasNext`.
        let _ = array.len();
        Self {
            iter: HxRef::new(IterState::Elements {
                array,
                position: 0,
                read: Array::get,
            }),
        }
    }

    /// Builds a shared Haxe iterator from lazy protocol operations.
    ///
    /// Why
    /// - A nominal Haxe iterator may read mutable source state when `next()` executes.
    /// - Converting that object to a vector at a structural `Iterator<T>` boundary would freeze the
    ///   values too early and violate source semantics.
    ///
    /// What
    /// - Stores the compiler-generated `hasNext` and `next` adapters behind one shared cursor value.
    ///
    /// How
    /// - Each callback captures the same generated iterator object through cloned `HxRef` handles.
    /// - Only this explicitly lazy path boxes callbacks; `from_vec` remains an unboxed iterator.
    pub fn from_callbacks<H, N>(has_next: H, next: N) -> Self
    where
        H: Fn() -> bool + Send + Sync + 'static,
        N: Fn() -> T + Send + Sync + 'static,
    {
        Self::with_source(0, has_next, next)
    }

    fn with_source<H, N>(source: usize, has_next: H, next: N) -> Self
    where
        H: Fn() -> bool + Send + Sync + 'static,
        N: Fn() -> T + Send + Sync + 'static,
    {
        Self {
            iter: HxRef::new(IterState::Callbacks {
                source,
                has_next: Box::new(has_next),
                next: Box::new(next),
            }),
        }
    }

    /// The record `{hasNext: ..., next: ...}` as an iterator. Each step reads the record's functions as they
    /// are then, because Haxe lets the program replace them.
    pub fn from_record(record: HxRef<Anon>) -> Self
    where
        T: 'static,
    {
        if record.is_null() {
            return Self::default();
        }
        let source = record.clone();
        Self::with_source(
            record.ptr_usize(),
            move || {
                let has_next = source
                    .borrow()
                    .get_ref::<HxDynRef<dyn Fn() -> bool + Send + Sync>>("hasNext");
                has_next()
            },
            move || {
                let next = record
                    .borrow()
                    .get_ref::<HxDynRef<dyn Fn() -> T + Send + Sync>>("next");
                next()
            },
        )
    }

    /// `has_next()` and then `next()`, as a loop does for each element, with one lock for both.
    fn step(&self) -> Option<T> {
        match &mut *self.iter.borrow_mut() {
            IterState::Values(values) => values.next(),
            IterState::Elements {
                array,
                position,
                read,
            } => {
                let value = read(array, *position)?;
                *position += 1;
                Some(value)
            }
            IterState::Callbacks { has_next, next, .. } => has_next().then(next),
        }
    }

    pub fn has_next(&self) -> bool {
        let mut iter = self.iter.borrow_mut();
        match &mut *iter {
            IterState::Values(values) => values.peek().is_some(),
            IterState::Elements {
                array, position, ..
            } => *position < array.len(),
            IterState::Callbacks { has_next, .. } => has_next(),
        }
    }

    #[allow(non_snake_case)]
    pub fn hasNext(&self) -> bool {
        self.has_next()
    }

    pub fn next(&self) -> T {
        let mut iter = self.iter.borrow_mut();
        match &mut *iter {
            IterState::Values(values) => values
                .next()
                .expect("hxrt::iter::Iter.next() called when exhausted"),
            IterState::Elements {
                array,
                position,
                read,
            } => {
                let value = read(array, *position);
                *position += 1;
                value.unwrap_or_else(|| {
                    crate::dynamic::throw_text(String::from("The iterator has no more elements"))
                })
            }
            IterState::Callbacks { next, .. } => next(),
        }
    }
}

impl Iter<HxRef<Anon>> {
    /// `array.keyValueIterator()`, which reads the array at each step as `from_array` does.
    pub fn from_array_entries<T>(array: Array<T>) -> Self
    where
        T: Any + Clone + Send + Sync + 'static,
    {
        let _ = array.len();
        let position = std::sync::Arc::new(AtomicUsize::new(0));
        let (source, at) = (array.clone(), position.clone());
        Self::from_callbacks(
            move || at.load(Ordering::Relaxed) < source.len(),
            move || {
                let index = position.fetch_add(1, Ordering::Relaxed);
                match array.get(index) {
                    Some(value) => key_value(index as i32, value),
                    None => crate::dynamic::throw_text(String::from(
                        "The iterator has no more elements",
                    )),
                }
            },
        )
    }
}

#[cfg(test)]
mod tests {
    use super::{key_value, Iter};
    use crate::cell::HxRef;
    use crate::dynamic::Dynamic;

    #[test]
    fn callback_iter_reads_lazily_and_shares_cursor() {
        let state = HxRef::new(vec![7_i32]);
        let has_state = state.clone();
        let next_state = state.clone();
        let iterator = Iter::from_callbacks(
            move || !has_state.borrow().is_empty(),
            move || next_state.borrow_mut().remove(0),
        );
        let alias = iterator.clone();

        state.borrow_mut()[0] = 9;

        assert!(alias.has_next());
        assert_eq!(iterator.next(), 9);
        assert!(!alias.has_next());
    }

    #[test]
    fn key_value_records_keep_dynamic_values_unwrapped() {
        let record = key_value(1_i32, Dynamic::from(true));
        let value = record.borrow().get_dyn("value");
        assert_eq!(value.downcast_ref::<bool>(), Some(&true));
        // Code that is generic over the value type reads it with `get`.
        let generic: Dynamic = record.borrow().get("value");
        assert_eq!(generic.downcast_ref::<bool>(), Some(&true));
        let empty = key_value(1_i32, Dynamic::null());
        assert!(empty.borrow().get_dyn("value").is_null());
    }

    #[test]
    fn key_value_records_preserve_shared_alias_mutation() {
        let record = key_value(String::from("before"), 1_i32);
        let alias = record.clone();

        alias.borrow_mut().set("key", String::from("after"));
        alias.borrow_mut().set("value", 2_i32);

        assert!(record.ptr_eq(&alias));
        assert_eq!(record.borrow().get::<String>("key"), "after");
        assert_eq!(record.borrow().get::<i32>("value"), 2);
    }
}
