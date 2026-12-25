//! Arrays held in a `Dynamic`.
//!
//! Why
//! - `var d:Dynamic = [new Dog()]; d[0]; d.push(x);` names no element type, so only the running program
//!   knows how to read or store an element.
//!
//! What / How
//! - [`Elements`] converts the elements of one `Array<T>` from and to `Dynamic`. The runtime has one for
//!   each basic type. The compiler makes one for any other element type that a program boxes.
//! - [`UntypedArray`] is that array without its type. Every Haxe array method is written once on top of it.

use crate::anon::Anon;
use crate::array::Array;
use crate::cell::{HxDynRef, HxRc, HxRef, HxShare};
use crate::dynamic::{call, eq, from_function, function_of, to_int, Dynamic, PayloadOps};
use crate::exception::throw;
use crate::string::HxString;
use std::any::Any;
use std::sync::atomic::{AtomicUsize, Ordering};
use std::sync::Arc;

/// The element conversions of `Array<T>`.
pub struct Elements<T: 'static> {
    wrap: fn(T) -> Dynamic,
    unwrap: fn(Dynamic) -> T,
    /// The value of a slot that nothing was stored in.
    empty: fn() -> T,
}

impl<T: 'static> Elements<T> {
    pub const fn new(wrap: fn(T) -> Dynamic, unwrap: fn(Dynamic) -> T, empty: fn() -> T) -> Self {
        Elements {
            wrap,
            unwrap,
            empty,
        }
    }

    /// The access to an array of a type parameter, whose empty value is not known. Only `Array<T>` types that
    /// `basic` does not know use it, and storing past their end throws.
    pub const fn of(wrap: fn(T) -> Dynamic, unwrap: fn(Dynamic) -> T) -> Self {
        Elements::new(wrap, unwrap, || {
            throw(Dynamic::from(String::from(
                "Cannot store past the end of this array",
            )))
        })
    }
}

/// What the array methods need to know about an array of any element type. `array` is the boxed array.
pub trait UntypedArray: Sync {
    fn len(&self, array: &dyn Any) -> usize;
    fn get(&self, array: &dyn Any, index: usize) -> Option<Dynamic>;
    fn set(&self, array: &dyn Any, index: usize, value: Dynamic);
    fn insert(&self, array: &dyn Any, index: usize, value: Dynamic);
    fn remove(&self, array: &dyn Any, index: usize) -> Dynamic;
    /// A new array with the same element type, boxed as `like` is.
    fn collect(&self, like: &Dynamic, values: Vec<Dynamic>) -> Dynamic;
}

impl<T: Clone + HxShare + 'static> UntypedArray for Elements<T> {
    fn len(&self, array: &dyn Any) -> usize {
        typed::<T>(array).len()
    }

    fn get(&self, array: &dyn Any, index: usize) -> Option<Dynamic> {
        typed::<T>(array).get(index).map(self.wrap)
    }

    fn set(&self, array: &dyn Any, index: usize, value: Dynamic) {
        typed::<T>(array).set_haxe(index, (self.unwrap)(value), self.empty);
    }

    fn insert(&self, array: &dyn Any, index: usize, value: Dynamic) {
        typed::<T>(array).insert(index as i32, (self.unwrap)(value));
    }

    fn remove(&self, array: &dyn Any, index: usize) -> Dynamic {
        let removed = typed::<T>(array).splice(index as i32, 1);
        removed.get(0).map_or_else(Dynamic::null, self.wrap)
    }

    fn collect(&self, like: &Dynamic, values: Vec<Dynamic>) -> Dynamic {
        like.with_array(Array::from_vec(
            values.into_iter().map(self.unwrap).collect(),
        ))
    }
}

fn typed<T: 'static>(array: &dyn Any) -> &Array<T> {
    array
        .downcast_ref()
        .expect("array operations belong to their own element type")
}

fn from_text<T: 'static>(value: Dynamic, convert: fn(&str) -> T, empty: fn() -> T) -> T {
    match crate::dynamic::as_str(&value) {
        Some(text) => convert(text),
        None if value.is_null() => empty(),
        None => refuse(&value),
    }
}

/// Refuses to store an untyped value in an array whose elements have no conversion from one.
pub fn misfit<T>(value: Dynamic) -> T {
    refuse(&value)
}

fn refuse(value: &Dynamic) -> ! {
    throw(Dynamic::from(format!(
        "Cannot store {} in this array",
        value.to_haxe_string()
    )))
}

fn exact<T: Copy + 'static>(value: Dynamic) -> T {
    match value.downcast_ref::<T>() {
        Some(value) => *value,
        None => refuse(&value),
    }
}

static UNTYPED: Elements<Dynamic> = Elements::new(|value| value, |value| value, Dynamic::null);
static INTS: Elements<i32> = Elements::new(Dynamic::from, exact, || 0);
static FLOATS: Elements<f64> = Elements::new(
    Dynamic::from,
    |value| match value.downcast_ref::<i32>() {
        Some(whole) => f64::from(*whole),
        None => exact(value),
    },
    || 0.0,
);
static BOOLS: Elements<bool> = Elements::new(Dynamic::from, exact, || false);
static NATIVE_TEXTS: Elements<String> = Elements::new(
    Dynamic::from,
    |value| from_text(value, |text| String::from(text), String::new),
    String::new,
);
static TEXTS: Elements<HxString> = Elements::new(
    |text| {
        if text.is_null() {
            Dynamic::null()
        } else {
            Dynamic::from(text)
        }
    },
    |value| from_text(value, |text| HxString::from(text), HxString::null),
    HxString::null,
);

/// An array of a basic element type, which is boxed without its own operations.
pub(crate) fn basic(array: &dyn Any) -> Option<&'static dyn UntypedArray> {
    fn holds<T: 'static>(
        array: &dyn Any,
        elements: &'static dyn UntypedArray,
    ) -> Option<&'static dyn UntypedArray> {
        array.is::<Array<T>>().then_some(elements)
    }
    holds::<Dynamic>(array, &UNTYPED)
        .or_else(|| holds::<i32>(array, &INTS))
        .or_else(|| holds::<f64>(array, &FLOATS))
        .or_else(|| holds::<bool>(array, &BOOLS))
        .or_else(|| holds::<String>(array, &NATIVE_TEXTS))
        .or_else(|| holds::<HxString>(array, &TEXTS))
}

/// The text of an array: its elements between brackets.
pub(crate) fn text(elements: &dyn UntypedArray, array: &dyn Any) -> String {
    format!("[{}]", join(elements, array, ","))
}

fn join(elements: &dyn UntypedArray, array: &dyn Any, separator: &str) -> String {
    let nesting = crate::dynamic::Nesting::enter();
    let texts: Vec<String> = values(elements, array)
        .iter()
        .map(|value| nesting.text(value))
        .collect();
    texts.join(separator)
}

pub(crate) fn values(elements: &dyn UntypedArray, array: &dyn Any) -> Vec<Dynamic> {
    (0..elements.len(array))
        .map_while(|index| elements.get(array, index))
        .collect()
}

/// The start and end of a part of an array, as `Array.slice` counts them.
fn range(length: usize, start: i32, end: Option<i32>) -> std::ops::Range<usize> {
    let position = |at: i32| {
        if at < 0 {
            length.saturating_sub(at.unsigned_abs() as usize)
        } else {
            (at as usize).min(length)
        }
    };
    let start = position(start);
    start..end.map_or(length, position).max(start)
}

/// Calls the array method `name`, or gives `None` when Haxe arrays have no such method.
///
/// `boxed` is the array as the caller holds it. `string` boxes a text as the program's String type.
pub(crate) fn call_method(
    boxed: &Dynamic,
    elements: &dyn UntypedArray,
    array: &dyn Any,
    name: &str,
    arguments: &[Dynamic],
    string: fn(String) -> Dynamic,
) -> Option<Dynamic> {
    let argument = |index: usize| arguments.get(index).cloned().unwrap_or_else(Dynamic::null);
    let number = |index: usize| {
        let value = argument(index);
        (!value.is_null()).then(|| to_int(&value))
    };
    let length = elements.len(array);
    let find = |from: usize| {
        let wanted = argument(0);
        values(elements, array)
            .iter()
            .enumerate()
            .skip(from)
            .find(|(_, value)| eq(value, &wanted))
            .map(|(index, _)| index)
    };
    let place = |found: Option<usize>| Dynamic::from(found.map_or(-1, |index| index as i32));
    Some(match name {
        "push" => {
            elements.insert(array, length, argument(0));
            Dynamic::from(length as i32 + 1)
        }
        "pop" | "shift" if length == 0 => Dynamic::null(),
        "pop" => elements.remove(array, length - 1),
        "shift" => elements.remove(array, 0),
        "unshift" => {
            elements.insert(array, 0, argument(0));
            Dynamic::null()
        }
        "insert" => {
            elements.insert(
                array,
                range(length, to_int(&argument(0)), None).start,
                argument(1),
            );
            Dynamic::null()
        }
        "remove" => {
            let found = find(0);
            if let Some(index) = found {
                elements.remove(array, index);
            }
            Dynamic::from(found.is_some())
        }
        "contains" => Dynamic::from(find(0).is_some()),
        "indexOf" => place(find(range(length, number(1).unwrap_or(0), None).start)),
        "lastIndexOf" => {
            let wanted = argument(0);
            let last = match number(1) {
                Some(from) if from < 0 => from + length as i32,
                Some(from) => from,
                None => length as i32 - 1,
            };
            place((0..length).rev().find(|&index| {
                index as i32 <= last
                    && elements
                        .get(array, index)
                        .is_some_and(|value| eq(&value, &wanted))
            }))
        }
        "join" => {
            let separator = argument(0).to_haxe_string();
            string(join(elements, array, &separator))
        }
        "toString" => string(text(elements, array)),
        "copy" => elements.collect(boxed, values(elements, array)),
        "concat" => {
            let mut all = values(elements, array);
            all.extend(argument(0).array_values());
            elements.collect(boxed, all)
        }
        "slice" => {
            let part = range(length, to_int(&argument(0)), number(1));
            elements.collect(boxed, values(elements, array)[part].to_vec())
        }
        "splice" => {
            let count = to_int(&argument(1));
            let start = range(length, to_int(&argument(0)), None).start;
            let count = usize::try_from(count).unwrap_or(0).min(length - start);
            let removed = (0..count).map(|_| elements.remove(array, start)).collect();
            elements.collect(boxed, removed)
        }
        "reverse" => {
            for (index, value) in values(elements, array).into_iter().rev().enumerate() {
                elements.set(array, index, value);
            }
            Dynamic::null()
        }
        "sort" => {
            let compare = argument(0);
            let mut sorted = values(elements, array);
            sorted.sort_by(|a, b| to_int(&call(&compare, vec![a.clone(), b.clone()])).cmp(&0));
            for (index, value) in sorted.into_iter().enumerate() {
                elements.set(array, index, value);
            }
            Dynamic::null()
        }
        "map" => {
            let mapped = values(elements, array)
                .into_iter()
                .map(|value| call(&argument(0), vec![value]))
                .collect();
            Dynamic::from_ref(Array::from_vec(mapped))
        }
        "filter" => {
            let keep = |value: &Dynamic| {
                call(&argument(0), vec![value.clone()])
                    .downcast_ref::<bool>()
                    .copied()
                    .unwrap_or(false)
            };
            let kept = values(elements, array).into_iter().filter(keep).collect();
            elements.collect(boxed, kept)
        }
        "resize" => {
            let wanted = usize::try_from(to_int(&argument(0))).unwrap_or(0);
            for index in (wanted..length).rev() {
                elements.remove(array, index);
            }
            if wanted > length {
                elements.set(array, wanted, Dynamic::null());
                elements.remove(array, wanted);
            }
            Dynamic::null()
        }
        "iterator" | "keyValueIterator" => iterator(boxed, name == "keyValueIterator"),
        _ => return None,
    })
}

type Test = HxDynRef<crate::hx_dyn!(Fn() -> bool)>;
type Step = HxDynRef<crate::hx_dyn!(Fn() -> Dynamic)>;

static TEST: PayloadOps = PayloadOps::function(
    |function, _| Dynamic::from(function_of::<Test>(function)()),
    0,
);
static STEP: PayloadOps = PayloadOps::function(|function, _| function_of::<Step>(function)(), 0);

/// The record `{hasNext, next}` that an array's iterator is to code without types. As in Haxe, it sees
/// elements that are added while it runs.
fn iterator(boxed: &Dynamic, with_keys: bool) -> Dynamic {
    let position = Arc::new(AtomicUsize::new(0));
    let (array, at) = (boxed.clone(), position.clone());
    let has_next = move || {
        array
            .as_array()
            .is_some_and(|(array, elements)| at.load(Ordering::Relaxed) < elements.len(array))
    };
    let array = boxed.clone();
    let next = move || {
        let index = position.fetch_add(1, Ordering::Relaxed);
        let value = array
            .as_array()
            .and_then(|(array, elements)| elements.get(array, index))
            .unwrap_or_else(Dynamic::null);
        if !with_keys {
            return value;
        }
        let mut item = Anon::new();
        item.set("key", index as i32);
        item.set_dyn("value", value);
        Dynamic::from_ref(HxRef::new(item))
    };
    let mut record = Anon::new();
    let has_next: Test = HxDynRef::new(HxRc::new(has_next));
    let next: Step = HxDynRef::new(HxRc::new(next));
    record.set_dyn("hasNext", from_function(has_next, &TEST));
    record.set_dyn("next", from_function(next, &STEP));
    Dynamic::from_ref(HxRef::new(record))
}
