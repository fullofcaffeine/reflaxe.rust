use crate::cell::{HxDynRef, HxRef};
use crate::hxref::HxRefLike;

/// Identity comparison for `HxRc`-backed values.
///
/// reflaxe.rust models Haxe reference types as `HxRc<...>` (e.g. `HxRef<T> = HxRc<HxCell<T>>`,
/// interface values as `HxRc<dyn Trait>`, polymorphic base classes as `HxRc<dyn BaseTrait>`, etc).
/// Haxe `==` for objects is **reference equality**, so we need a stable way to compare these values
/// without requiring `T: PartialEq`.
pub trait RcPtrEq {
    fn rc_ptr_eq(&self, other: &Self) -> bool;
}

impl<T: ?Sized> RcPtrEq for HxDynRef<T> {
    fn rc_ptr_eq(&self, other: &Self) -> bool {
        self.ptr_eq(other)
    }
}

impl<T> RcPtrEq for HxRef<T> {
    fn rc_ptr_eq(&self, other: &Self) -> bool {
        self.ptr_eq(other)
    }
}

// Metal holds an object of a class with subclasses, or an interface value, directly as an `Arc`.
impl<T: ?Sized> RcPtrEq for std::sync::Arc<T> {
    fn rc_ptr_eq(&self, other: &Self) -> bool {
        self.ptr_usize() == other.ptr_usize()
    }
}

/// `hxrt::array::Array<T>`
///
/// Shared, mutable array storage matching Haxe `Array<T>` semantics.
///
/// Why
/// - In Haxe, `Array<T>` is a **mutable reference type**:
///   - assignment aliases (`var b = a; b.push(x)` mutates `a`)
///   - passing to functions aliases
///   - values remain usable after calls (no Rust-style moves)
/// - A plain Rust `Vec<T>` is an owned value that moves by default, and does not alias on assignment.
///
/// What
/// - A lightweight wrapper around `HxRef<Vec<T>>`.
/// - Cloning an `Array<T>` is cheap (it clones the `HxRc`, not the underlying elements).
///
/// How
/// - Mutation is performed through interior mutability (`HxCell`), so methods can take `&self`.
/// - Indexing helpers return owned `T` values by cloning, which aligns with how the backend models
///   Haxe "reusable values" semantics.
#[derive(Debug)]
pub struct Array<T> {
    inner: HxRef<Vec<T>>,
}

impl<T> Array<T> {
    /// Whether more than one handle to this array exists.
    pub(crate) fn is_shared(&self) -> bool {
        self.inner
            .as_arc_opt()
            .is_some_and(|array| std::sync::Arc::strong_count(array) > 1)
    }
}

/// A clone is another handle to the same array, so the elements need no `Clone`.
impl<T> Clone for Array<T> {
    #[inline]
    fn clone(&self) -> Self {
        Array {
            inner: self.inner.clone(),
        }
    }
}

/// The default array is null, for every element type: a read outside an array of arrays gives it.
impl<T> Default for Array<T> {
    #[inline]
    fn default() -> Self {
        Array::null()
    }
}

// Haxe array equality (`==`) is reference equality, not deep equality. Implement `PartialEq`
// accordingly so compiler-emitted derives (e.g. enums that carry `Array<T>` fields) compile
// without requiring `T: PartialEq`.
impl<T> PartialEq for Array<T> {
    #[inline]
    fn eq(&self, other: &Self) -> bool {
        self.inner.ptr_eq(&other.inner)
    }
}

impl<T> Eq for Array<T> {}

pub type SliceCallback<T, R> = HxDynRef<dyn Fn(&[T]) -> R + Send + Sync>;
pub type MutSliceCallback<T, R> = HxDynRef<dyn Fn(&mut [T]) -> R + Send + Sync>;

/// Borrow-aware array iterator used by portable fast-path loop lowering.
///
/// Why
/// - `Array::iter()` clones the entire backing `Vec<T>` before iteration to preserve snapshot
///   semantics in every context.
/// - For compiler-proven safe loops, we want to avoid that eager whole-array clone.
///
/// What
/// - Stores a shared reference to the backing array and clones each element lazily as `next()`
///   is requested.
/// - Captures the logical length at construction time so iteration stays bounded to the original
///   loop extent.
///
/// How
/// - Each `next()` call takes a short-lived read borrow to fetch one element by index.
/// - No long-lived lock guard is held across loop bodies, avoiding lock-order pitfalls.
#[derive(Debug)]
pub struct BorrowedIter<T> {
    inner: HxRef<Vec<T>>,
    index: usize,
    limit: usize,
}

impl<T> Iterator for BorrowedIter<T>
where
    T: Clone,
{
    type Item = T;

    fn next(&mut self) -> Option<Self::Item> {
        if self.index >= self.limit {
            return None;
        }

        let item = {
            let borrow = self.inner.borrow();
            borrow.get(self.index).cloned()
        };
        self.index += 1;
        item
    }
}

impl<T> crate::hxref::HxNullRef for Array<T> {
    #[inline]
    fn hx_null() -> Self {
        Array::null()
    }
}

impl<T> HxRefLike for Array<T> {
    fn ptr_usize(&self) -> usize {
        self.inner.ptr_usize()
    }
}

impl<T> Array<T> {
    pub fn new() -> Self {
        Self {
            inner: HxRef::new(Vec::new()),
        }
    }

    pub fn from_vec(vec: Vec<T>) -> Self {
        Self {
            inner: HxRef::new(vec),
        }
    }

    /// Null array value (Haxe default for uninitialized `Array<T>`).
    #[inline]
    pub fn null() -> Self {
        Self {
            inner: HxRef::null(),
        }
    }

    #[inline]
    pub fn is_null(&self) -> bool {
        self.inner.is_null()
    }

    pub fn to_vec(&self) -> Vec<T>
    where
        T: Clone,
    {
        self.inner.borrow().clone()
    }

    pub fn len(&self) -> usize {
        self.inner.borrow().len()
    }

    pub fn is_empty(&self) -> bool {
        self.inner.borrow().is_empty()
    }

    pub fn push(&self, value: T) -> i32 {
        self.inner.borrow_mut().push(value);
        self.len() as i32
    }

    pub fn pop(&self) -> Option<T> {
        self.inner.borrow_mut().pop()
    }

    pub fn set(&self, index: usize, value: T) {
        self.inner.borrow_mut()[index] = value;
    }

    /// Haxe array assignment semantics: `array[index] = value`.
    ///
    /// Why
    /// - Haxe allows assigning past the current length, which grows the array and fills
    ///   intermediate slots with `null`.
    /// - A direct `Vec` index assignment would panic on out-of-bounds indices.
    ///
    /// What
    /// - Grows the backing vector when needed.
    /// - Uses a lazy `fill` closure so callers can provide the correct "null" value for `T`
    ///   without paying to construct it for in-bounds writes.
    ///
    /// How
    /// - An index inside the array comes first, because loops that update elements take it.
    /// - When `index == len`, this is an append (no fill value needed).
    /// - When `index > len`, extend to `index` with `fill()` and then push `value`.
    #[inline]
    pub fn set_haxe<F>(&self, index: usize, value: T, fill: F)
    where
        T: Clone,
        F: Fn() -> T,
    {
        let mut inner = self.inner.borrow_mut();
        if let Some(slot) = inner.get_mut(index) {
            *slot = value;
            return;
        }
        drop(inner);
        self.extend_to(index, value, fill);
    }

    /// The rare part of `set_haxe`: the index is at or past the end. Kept apart so loops that update
    /// elements inline only the common part.
    #[cold]
    fn extend_to<F>(&self, index: usize, value: T, fill: F)
    where
        T: Clone,
        F: Fn() -> T,
    {
        // A negative Haxe index arrives as a huge position. Growing that far would end the program.
        if index > i32::MAX as usize {
            crate::exception::throw(crate::dynamic::from(String::from("Invalid array index")));
        }
        let mut inner = self.inner.borrow_mut();
        // Another thread may have extended the array since `set_haxe` looked.
        if let Some(slot) = inner.get_mut(index) {
            *slot = value;
            return;
        }
        if index > inner.len() {
            inner.resize(index, fill());
        }
        inner.push(value);
    }

    pub fn get(&self, index: usize) -> Option<T>
    where
        T: Clone,
    {
        self.inner.borrow().get(index).cloned()
    }

    pub fn get_unchecked(&self, index: usize) -> T
    where
        T: Clone,
    {
        self.inner.borrow()[index].clone()
    }

    /// Iterator helper used by codegen for `for (x in array)` loops.
    ///
    /// Returns an owned iterator so the borrow guard does not escape.
    pub fn iter(&self) -> std::vec::IntoIter<T>
    where
        T: Clone,
    {
        self.to_vec().into_iter()
    }

    /// Iterator helper for compiler fast paths that avoid full-array eager cloning.
    ///
    /// This is intended for analyzers/lowerings that can prove loop bodies do not mutate the
    /// iterated array. Compared to `iter()`, it clones elements lazily one-by-one.
    pub fn iter_borrowed(&self) -> BorrowedIter<T>
    where
        T: Clone,
    {
        BorrowedIter {
            inner: self.inner.clone(),
            index: 0,
            limit: self.len(),
        }
    }

    pub fn concat(&self, other: Array<T>) -> Array<T>
    where
        T: Clone,
    {
        let mut out = self.inner.borrow().clone();
        out.extend(other.inner.borrow().iter().cloned());
        Array::from_vec(out)
    }

    pub fn copy(&self) -> Array<T>
    where
        T: Clone,
    {
        Array::from_vec(self.inner.borrow().clone())
    }

    pub fn reverse(&self) {
        self.inner.borrow_mut().reverse();
    }

    pub fn shift(&self) -> Option<T> {
        let mut inner = self.inner.borrow_mut();
        if inner.is_empty() {
            None
        } else {
            Some(inner.remove(0))
        }
    }

    /// Set the logical length of the array (`array.length = n`).
    ///
    /// Haxe semantics:
    /// - If `n` is smaller than the current length, truncate.
    /// - If `n` is larger, extend and fill new slots with `fill()`.
    pub fn set_length_haxe<F>(&self, new_len: usize, fill: F)
    where
        T: Clone,
        F: Fn() -> T,
    {
        let mut inner = self.inner.borrow_mut();
        if new_len <= inner.len() {
            inner.truncate(new_len);
            return;
        }
        if new_len == inner.len() {
            return;
        }
        let fill_value = fill();
        inner.resize(new_len, fill_value);
    }

    pub fn unshift(&self, value: T) {
        self.inner.borrow_mut().insert(0, value);
    }

    pub fn insert(&self, pos: i32, value: T) {
        let mut inner = self.inner.borrow_mut();
        let len = inner.len() as i32;
        let mut pos = pos;
        if pos < 0 {
            pos += len;
        }
        let pos = pos.clamp(0, len) as usize;
        inner.insert(pos, value);
    }

    pub fn slice(&self, pos: i32, end: Option<i32>) -> Array<T>
    where
        T: Clone,
    {
        let inner = self.inner.borrow();
        let len = inner.len() as i32;
        let mut start = pos;
        if start < 0 {
            start += len;
        }
        start = start.clamp(0, len);

        let mut end = end.unwrap_or(len);
        if end < 0 {
            end += len;
        }
        end = end.clamp(0, len);

        if end < start {
            end = start;
        }

        Array::from_vec(inner[start as usize..end as usize].to_vec())
    }

    pub fn splice(&self, pos: i32, len: i32) -> Array<T> {
        let mut inner = self.inner.borrow_mut();
        let total = inner.len() as i32;

        let mut pos = pos;
        if pos < 0 {
            pos += total;
        }
        pos = pos.clamp(0, total);

        let len = len.max(0);
        let end = (pos + len).min(total);

        let removed: Vec<T> = inner.drain(pos as usize..end as usize).collect();
        Array::from_vec(removed)
    }

    pub fn resize(&self, len: i32)
    where
        T: Default,
    {
        self.resize_with(len, T::default);
    }

    /// `resize` for an element type without a Rust default: `fill` gives each added element.
    ///
    /// Generic code uses it, because only the compiler knows what Haxe's null is for a `T`.
    pub fn resize_with(&self, len: i32, fill: impl FnMut() -> T) {
        self.inner
            .borrow_mut()
            .resize_with(len.max(0) as usize, fill);
    }

    pub fn contains(&self, value: T) -> bool
    where
        T: PartialEq,
    {
        self.inner.borrow().contains(&value)
    }

    pub fn remove(&self, value: T) -> bool
    where
        T: PartialEq,
    {
        let mut inner = self.inner.borrow_mut();
        if let Some(pos) = inner.iter().position(|x| *x == value) {
            inner.remove(pos);
            true
        } else {
            false
        }
    }

    pub fn index_of(&self, value: T, from_index: Option<i32>) -> i32
    where
        T: PartialEq,
    {
        let inner = self.inner.borrow();
        let len = inner.len() as i32;
        if len == 0 {
            return -1;
        }

        let mut start = from_index.unwrap_or(0);
        if start < 0 {
            start += len;
        }
        start = start.clamp(0, len);

        for i in start..len {
            if inner[i as usize] == value {
                return i;
            }
        }
        -1
    }

    // Keep Haxe-style names for cases where codegen preserves them (e.g. `indexOf`).
    #[allow(non_snake_case)]
    pub fn indexOf(&self, value: T, from_index: Option<i32>) -> i32
    where
        T: PartialEq,
    {
        self.index_of(value, from_index)
    }

    pub fn last_index_of(&self, value: T, from_index: Option<i32>) -> i32
    where
        T: PartialEq,
    {
        let inner = self.inner.borrow();
        let len = inner.len() as i32;
        if len == 0 {
            return -1;
        }

        let mut start = from_index.unwrap_or(len - 1);
        if start < 0 {
            start += len;
        }
        start = start.clamp(0, len - 1);

        let mut i = start;
        loop {
            if inner[i as usize] == value {
                return i;
            }
            if i == 0 {
                break;
            }
            i -= 1;
        }
        -1
    }

    // Keep Haxe-style names for cases where codegen preserves them (e.g. `lastIndexOf`).
    #[allow(non_snake_case)]
    pub fn lastIndexOf(&self, value: T, from_index: Option<i32>) -> i32
    where
        T: PartialEq,
    {
        self.last_index_of(value, from_index)
    }

    /// Haxe `Array.sort`: a stable merge sort.
    ///
    /// - The comparator is Haxe code and may read this array, so no lock is held while it runs
    ///   (haxe_rust-at68). When it throws, the array keeps its old order.
    /// - Rust's own `sort_by` panics when the answers contradict each other, as in the common shuffle
    ///   `a.sort((x, y) -> Std.random(3) - 1)`. This one always ends, with all the elements.
    pub fn sort(&self, compare: HxDynRef<dyn Fn(T, T) -> i32 + Send + Sync>)
    where
        T: Clone,
    {
        let items = self.inner.borrow().clone();
        let in_order = |a: &T, b: &T| (*compare)(a.clone(), b.clone()) <= 0;
        let sorted = merge_sort(items, &in_order);
        *self.inner.borrow_mut() = sorted;
    }

    /// Haxe `Array.join`. The elements are copied out before they are formatted, so an element's
    /// `toString` can change this array without waiting for its lock (haxe_rust-f3dc).
    ///
    /// Each element is formatted straight into the result, without a temporary `String` per
    /// element (haxe_rust-j7q4). `Display` is the bound `ToString` was implemented through.
    pub fn join<S>(&self, sep: S) -> String
    where
        S: AsRef<str>,
        T: std::fmt::Display + Clone,
    {
        use std::fmt::Write as _;
        let sep = sep.as_ref();
        let mut out = String::new();
        for (index, item) in self.to_vec().iter().enumerate() {
            if index > 0 {
                out.push_str(sep);
            }
            let _ = write!(out, "{}", item);
        }
        out
    }

    #[allow(non_snake_case)]
    pub fn toString(&self) -> String
    where
        T: std::fmt::Display + Clone,
    {
        format!("[{}]", self.join(String::from(",")))
    }

    pub fn ptr_eq(&self, other: &Array<T>) -> bool {
        self.inner.ptr_eq(&other.inner)
    }
}

// Haxe object arrays use identity-based search semantics.
//
// IMPORTANT: We cannot use `T: PartialEq` for `HxRef<T>` or `HxRc<dyn Trait>` elements, because those
// types do not implement `PartialEq`. Instead, expose explicit ref-equality APIs, and let the
// compiler route `Array.contains/indexOf/lastIndexOf/remove` to these for object arrays.
impl<T> Array<T>
where
    T: RcPtrEq,
{
    #[allow(non_snake_case)]
    pub fn containsRef(&self, value: T) -> bool {
        self.inner.borrow().iter().any(|x| x.rc_ptr_eq(&value))
    }

    #[allow(non_snake_case)]
    pub fn removeRef(&self, value: T) -> bool {
        let mut inner = self.inner.borrow_mut();
        if let Some(pos) = inner.iter().position(|x| x.rc_ptr_eq(&value)) {
            inner.remove(pos);
            true
        } else {
            false
        }
    }

    #[allow(non_snake_case)]
    pub fn indexOfRef(&self, value: T, from_index: Option<i32>) -> i32 {
        let inner = self.inner.borrow();
        let len = inner.len() as i32;
        if len == 0 {
            return -1;
        }

        let mut start = from_index.unwrap_or(0);
        if start < 0 {
            start += len;
        }
        start = start.clamp(0, len);

        for i in start..len {
            if inner[i as usize].rc_ptr_eq(&value) {
                return i;
            }
        }
        -1
    }

    #[allow(non_snake_case)]
    pub fn lastIndexOfRef(&self, value: T, from_index: Option<i32>) -> i32 {
        let inner = self.inner.borrow();
        let len = inner.len() as i32;
        if len == 0 {
            return -1;
        }

        let mut start = from_index.unwrap_or(len - 1);
        if start < 0 {
            start += len;
        }
        start = start.clamp(0, len - 1);

        let mut i = start;
        loop {
            if inner[i as usize].rc_ptr_eq(&value) {
                return i;
            }
            if i == 0 {
                break;
            }
            i -= 1;
        }
        -1
    }
}

/// Borrow an `Array<T>` as a slice (`&[T]`) for the duration of the callback.
///
/// This is intended to support `rust.SliceTools.with(array, s -> ...)` without cloning the array into
/// a `Vec<T>`. The borrow is scoped to the call and cannot escape.
pub fn with_slice<T, R>(array: &Array<T>, f: SliceCallback<T, R>) -> R {
    let borrow = array.inner.borrow();
    f(borrow.as_slice())
}

/// Mutably borrow an `Array<T>` as a slice (`&mut [T]`) for the duration of the callback.
///
/// This enables zero-clone mutation patterns like `rust.MutSliceTools.with(array, s -> ...)`.
pub fn with_mut_slice<T, R>(array: &Array<T>, f: MutSliceCallback<T, R>) -> R {
    let mut borrow = array.inner.borrow_mut();
    f(borrow.as_mut_slice())
}

/// Sorts `items` so that `in_order` holds for neighbors, and keeps the order of equal elements.
fn merge_sort<T>(mut items: Vec<T>, in_order: &impl Fn(&T, &T) -> bool) -> Vec<T> {
    const SMALL: usize = 8;
    if items.len() <= SMALL {
        for end in 1..items.len() {
            let mut at = end;
            while at > 0 && !in_order(&items[at - 1], &items[at]) {
                items.swap(at - 1, at);
                at -= 1;
            }
        }
        return items;
    }
    let right = items.split_off(items.len() / 2);
    let mut left = merge_sort(items, in_order);
    let mut right = merge_sort(right, in_order);
    if in_order(&left[left.len() - 1], &right[0]) {
        left.append(&mut right);
        return left;
    }
    let mut merged = Vec::with_capacity(left.len() + right.len());
    let mut left = left.into_iter().peekable();
    let mut right = right.into_iter().peekable();
    while let (Some(a), Some(b)) = (left.peek(), right.peek()) {
        merged.extend(if in_order(a, b) {
            left.next()
        } else {
            right.next()
        });
    }
    merged.extend(left);
    merged.extend(right);
    merged
}

#[cfg(test)]
mod tests {
    use super::Array;
    use std::sync::{
        atomic::{AtomicUsize, Ordering},
        Arc,
    };

    #[derive(Debug)]
    struct CloneTracked {
        value: i32,
        clone_count: Arc<AtomicUsize>,
    }

    impl CloneTracked {
        fn new(value: i32, clone_count: Arc<AtomicUsize>) -> Self {
            Self { value, clone_count }
        }
    }

    impl Clone for CloneTracked {
        fn clone(&self) -> Self {
            self.clone_count.fetch_add(1, Ordering::SeqCst);
            Self {
                value: self.value,
                clone_count: Arc::clone(&self.clone_count),
            }
        }
    }

    #[test]
    fn iter_borrowed_clones_lazily_per_element() {
        let clone_count = Arc::new(AtomicUsize::new(0));
        let array = Array::from_vec(vec![
            CloneTracked::new(1, Arc::clone(&clone_count)),
            CloneTracked::new(2, Arc::clone(&clone_count)),
            CloneTracked::new(3, Arc::clone(&clone_count)),
        ]);

        assert_eq!(clone_count.load(Ordering::SeqCst), 0);
        let mut iter = array.iter_borrowed();
        // Contract: constructing the borrowed iterator must not clone the whole array.
        assert_eq!(clone_count.load(Ordering::SeqCst), 0);

        let first = iter.next().expect("first element");
        assert_eq!(first.value, 1);
        assert_eq!(clone_count.load(Ordering::SeqCst), 1);

        let second = iter.next().expect("second element");
        assert_eq!(second.value, 2);
        assert_eq!(clone_count.load(Ordering::SeqCst), 2);

        let third = iter.next().expect("third element");
        assert_eq!(third.value, 3);
        assert_eq!(clone_count.load(Ordering::SeqCst), 3);
        assert!(iter.next().is_none());
    }
}
