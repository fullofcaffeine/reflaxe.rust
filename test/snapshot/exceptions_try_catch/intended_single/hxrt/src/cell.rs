/// The form for programs that can use threads: atomic counters and a lock for each object.
#[cfg(not(feature = "single_thread"))]
mod kind {
    pub use parking_lot::{
        RwLock, RwLockReadGuard as HxReadGuard, RwLockWriteGuard as HxWriteGuard,
    };
    pub use std::sync::{Arc as Rc, Weak};

    /// A value that may be shared between threads. Every type that is `Send + Sync` has it.
    pub trait HxShare: Send + Sync {}
    impl<T: ?Sized + Send + Sync> HxShare for T {}

    /// A trait object type that may be shared between threads: `hx_dyn!(Fn() -> bool)`.
    #[macro_export]
    macro_rules! hx_dyn {
        ($($bound:tt)*) => { dyn $($bound)* + Send + Sync };
    }
}

/// The form for programs that cannot start a thread: plain counters and a borrow flag for each object.
///
/// Why
/// - Taking an uncontended lock costs more than most of the operations it protects. A heap kept in an
///   object runs about five times faster in this form (haxe_rust-ku0w).
///
/// What
/// - The compiler selects the `single_thread` feature for a program that has no way to start a thread.
/// - Both forms accept the same borrows. Where the shared form would wait forever for itself, this one
///   panics with "already borrowed".
///
/// How
/// - No type here is `Send` or `Sync`, and there is no `unsafe`. If the compiler is ever wrong about a
///   program, rustc rejects the generated crate. Each of these must fail to compile:
///
/// ```compile_fail
/// let object = hxrt::cell::HxRef::new(1);
/// std::thread::spawn(move || drop(object));
/// ```
/// ```compile_fail
/// let array = hxrt::array::Array::from_vec(vec![1]);
/// std::thread::spawn(move || drop(array));
/// ```
/// ```compile_fail
/// let value = hxrt::dynamic::from(1);
/// std::thread::spawn(move || drop(value));
/// ```
/// ```compile_fail
/// let function: hxrt::cell::HxRc<hxrt::hx_dyn!(Fn() -> bool)> = hxrt::cell::HxRc::new(|| true);
/// std::thread::spawn(move || drop(function));
/// ```
/// ```compile_fail
/// static SHARED: std::sync::OnceLock<hxrt::cell::HxCell<i32>> = std::sync::OnceLock::new();
/// ```
/// The same names do work on one thread:
/// ```
/// let object = hxrt::cell::HxRef::new(1);
/// *object.borrow_mut() += *hxrt::cell::HxRef::new(2).borrow();
/// assert_eq!(*object.borrow(), 3);
/// let function: hxrt::cell::HxRc<hxrt::hx_dyn!(Fn() -> bool)> = hxrt::cell::HxRc::new(|| true);
/// assert!(function());
/// assert_eq!(hxrt::array::Array::from_vec(vec![1]).len(), 1);
/// assert!(!hxrt::dynamic::from(1).is_null());
/// ```
#[cfg(feature = "single_thread")]
mod kind {
    pub use std::cell::{Ref as HxReadGuard, RefMut as HxWriteGuard};
    pub use std::rc::{Rc, Weak};

    #[derive(Debug, Default)]
    pub struct RwLock<T>(std::cell::RefCell<T>);

    impl<T> RwLock<T> {
        #[inline]
        pub fn new(value: T) -> Self {
            Self(std::cell::RefCell::new(value))
        }
        #[inline]
        pub fn read(&self) -> HxReadGuard<'_, T> {
            self.0.borrow()
        }
        #[inline]
        pub fn read_recursive(&self) -> HxReadGuard<'_, T> {
            self.0.borrow()
        }
        #[inline]
        pub fn write(&self) -> HxWriteGuard<'_, T> {
            self.0.borrow_mut()
        }
    }

    /// Every type has it: the program has one thread, so nothing is shared between threads.
    pub trait HxShare {}
    impl<T: ?Sized> HxShare for T {}

    #[macro_export]
    macro_rules! hx_dyn {
        ($($bound:tt)*) => { dyn $($bound)* };
    }
}

pub use kind::{HxReadGuard, HxShare, HxWriteGuard};
use kind::{Rc as Arc, RwLock, Weak};

/// The shared reference type used across generated crates and the hxrt runtime.
///
/// Why
/// - `reflaxe.rust` needs to support `sys.thread.*`, which implies running Haxe code on OS threads.
/// - A program without threads should not pay for them, so there are two forms (`mod kind`).
///
/// What
/// - `HxRc<T>`: shared ownership (`Arc<T>`, or `Rc<T>` with `single_thread`).
/// - `HxCell<T>`: interior-mutability cell with `borrow()` / `borrow_mut()` API compatible with
///   generated code (implemented with a `RwLock`, or a `RefCell` with `single_thread`).
/// - `HxRef<T>`: the canonical "Haxe object reference" (`HxRc<HxCell<T>>`).
///
/// How
/// - `borrow()` yields a read guard, `borrow_mut()` yields a write guard.
/// - The current `RwLock` permits concurrent readers and thread-safe interior mutation. It does not
///   make nested access to the same handle re-entrant; lowering must keep guards scoped and must not
///   hold a conflicting guard across user work.
pub type HxRc<T> = Arc<T>;

#[derive(Debug, Default)]
pub struct HxCell<T> {
    self_weak: Option<Weak<HxCell<T>>>,
    lock: RwLock<T>,
}

impl<T> HxCell<T> {
    #[inline]
    pub fn new(value: T) -> Self {
        Self {
            self_weak: None,
            lock: RwLock::new(value),
        }
    }

    /// Return a `HxRef<T>` pointing at the `HxCell<T>` allocation that owns `self`.
    ///
    /// This is only available for cells that live inside a `HxRef<T>` (i.e. allocated via
    /// `HxRef::new`). For standalone cells (static vars, locals), this throws "Null Access".
    ///
    /// Why
    /// - Haxe allows passing `this` as a value (`foo(this)`), returning it, storing it, etc.
    /// - Generated instance methods receive `&HxRefCell<T>` (`&HxCell<T>`), which is not itself an
    ///   owning reference.
    ///
    /// How
    /// - `HxRef::new` allocates `Arc<HxCell<T>>` via `Arc::new_cyclic`, storing a `Weak` pointer to
    ///   itself into `self_weak`.
    /// - `self_ref()` upgrades that `Weak` back into an `Arc` and wraps it as `HxRef<T>`.
    #[inline]
    pub fn self_ref(&self) -> HxRef<T> {
        match &self.self_weak {
            Some(w) => match w.upgrade() {
                Some(rc) => HxRef(Some(rc)),
                None => crate::exception::throw(crate::dynamic::from(String::from("Null Access"))),
            },
            None => crate::exception::throw(crate::dynamic::from(String::from("Null Access"))),
        }
    }

    #[inline]
    pub fn borrow(&self) -> HxReadGuard<'_, T> {
        self.lock.read()
    }

    /// A read lock that the thread can also take while it reads the same value already.
    ///
    /// A plain second read lock waits forever when another thread is waiting to write in between.
    #[inline]
    pub(crate) fn borrow_again(&self) -> HxReadGuard<'_, T> {
        self.lock.read_recursive()
    }

    #[inline]
    pub fn borrow_mut(&self) -> HxWriteGuard<'_, T> {
        self.lock.write()
    }
}

/// Nullable reference to an interior-mutable Haxe value.
///
/// Why
/// - In Haxe, all class instances can be `null` by default.
/// - Rust references and `Arc<T>` are non-nullable, so we need an explicit null representation.
/// - We also want a consistent `borrow()` / `borrow_mut()` API for generated code.
///
/// What
/// - Wraps `Option<Arc<HxCell<T>>>`.
/// - `Default` is `null`, so uninitialized fields/locals behave like Haxe.
///
/// How
/// - `borrow()` / `borrow_mut()` throw a catchable Haxe exception on null dereference
///   (implemented via `hxrt::exception::throw`, not a Rust `unwrap()` panic).
#[derive(Debug)]
pub struct HxRef<T>(Option<HxRc<HxCell<T>>>);

impl<T> Clone for HxRef<T> {
    #[inline]
    fn clone(&self) -> Self {
        Self(self.0.clone())
    }
}

impl<T> PartialEq for HxRef<T> {
    #[inline]
    fn eq(&self, other: &Self) -> bool {
        self.ptr_eq(other)
    }
}

impl<T> Eq for HxRef<T> {}

impl<T> Default for HxRef<T> {
    #[inline]
    fn default() -> Self {
        Self::null()
    }
}

impl<T> HxRef<T> {
    #[inline]
    pub fn new(value: T) -> Self {
        // Store a self-`Weak` inside `HxCell` so instance methods can recover a `HxRef<T>` for `this`.
        Self(Some(HxRc::new_cyclic(|weak| HxCell {
            self_weak: Some(weak.clone()),
            lock: RwLock::new(value),
        })))
    }

    #[inline]
    pub fn null() -> Self {
        Self(None)
    }

    #[inline]
    pub fn is_null(&self) -> bool {
        self.0.is_none()
    }

    #[inline]
    pub fn is_some(&self) -> bool {
        self.0.is_some()
    }

    #[inline]
    pub fn ptr_eq(&self, other: &Self) -> bool {
        match (&self.0, &other.0) {
            (None, None) => true,
            (Some(a), Some(b)) => HxRc::ptr_eq(a, b),
            _ => false,
        }
    }

    #[inline]
    fn unwrap_cell(&self) -> &HxCell<T> {
        match &self.0 {
            Some(rc) => rc.as_ref(),
            None => crate::exception::throw(crate::dynamic::from(String::from("Null Access"))),
        }
    }

    #[inline]
    pub fn borrow(&self) -> HxReadGuard<'_, T> {
        self.unwrap_cell().borrow()
    }

    #[inline]
    pub fn borrow_mut(&self) -> HxWriteGuard<'_, T> {
        self.unwrap_cell().borrow_mut()
    }

    /// A copy of the value, read under a lock that is released before this returns.
    ///
    /// Reads of a captured local (a shared cell) use this. With `*cell.borrow()` the read guard would
    /// live until the end of the statement, so a later write to the same cell in that statement
    /// (`n + bump()` where `bump` assigns `n`) would wait forever (haxe_rust-lqbc).
    #[inline]
    pub fn get_value(&self) -> T
    where
        T: Clone,
    {
        self.borrow().clone()
    }
}

impl<T> std::ops::Deref for HxRef<T> {
    type Target = HxCell<T>;

    #[inline]
    fn deref(&self) -> &Self::Target {
        self.unwrap_cell()
    }
}

impl<T> From<HxRc<HxCell<T>>> for HxRef<T> {
    #[inline]
    fn from(value: HxRc<HxCell<T>>) -> Self {
        Self(Some(value))
    }
}

impl<T> HxRef<T> {
    #[inline]
    pub fn as_arc_opt(&self) -> Option<&HxRc<HxCell<T>>> {
        self.0.as_ref()
    }
}

/// Nullable shared reference for unsized values (trait objects, closures, etc.).
///
/// This is used for values that cannot live inside `HxCell<T>` (because `T` is `?Sized`),
/// such as `dyn Trait` objects.
pub struct HxDynRef<T: ?Sized>(Option<HxRc<T>>);

/// Prints `null` or the referenced value's address: the value is usually a trait object or a function,
/// which has no `Debug` of its own. A generated enum whose argument is a function derives `Debug`
/// through this (haxe_rust-t5jx).
impl<T: ?Sized> std::fmt::Debug for HxDynRef<T> {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        match &self.0 {
            None => f.write_str("null"),
            Some(rc) => write!(f, "HxDynRef({:p})", HxRc::as_ptr(rc) as *const ()),
        }
    }
}

/// Haxe compares objects and functions by identity: two references are equal when both are null or
/// both point to the same value. A generated enum whose argument is a function or a nullable object
/// derives `PartialEq` through this (haxe_rust-t5jx).
impl<T: ?Sized> PartialEq for HxDynRef<T> {
    fn eq(&self, other: &Self) -> bool {
        match (&self.0, &other.0) {
            (None, None) => true,
            (Some(a), Some(b)) => std::ptr::addr_eq(HxRc::as_ptr(a), HxRc::as_ptr(b)),
            _ => false,
        }
    }
}

impl<T: ?Sized> Clone for HxDynRef<T> {
    #[inline]
    fn clone(&self) -> Self {
        Self(self.0.clone())
    }
}

impl<T: ?Sized> Default for HxDynRef<T> {
    #[inline]
    fn default() -> Self {
        Self::null()
    }
}

impl<T: ?Sized> HxDynRef<T> {
    #[inline]
    pub fn new(value: HxRc<T>) -> Self {
        Self(Some(value))
    }

    #[inline]
    pub fn null() -> Self {
        Self(None)
    }

    #[inline]
    pub fn is_null(&self) -> bool {
        self.0.is_none()
    }

    #[inline]
    pub fn is_some(&self) -> bool {
        self.0.is_some()
    }

    #[inline]
    pub fn ptr_eq(&self, other: &Self) -> bool {
        match (&self.0, &other.0) {
            (None, None) => true,
            (Some(a), Some(b)) => HxRc::ptr_eq(a, b),
            _ => false,
        }
    }

    #[inline]
    fn unwrap_arc(&self) -> &HxRc<T> {
        match &self.0 {
            Some(rc) => rc,
            None => crate::exception::throw(crate::dynamic::from(String::from("Null Access"))),
        }
    }
}

impl<T: ?Sized> std::ops::Deref for HxDynRef<T> {
    type Target = T;

    #[inline]
    fn deref(&self) -> &Self::Target {
        self.unwrap_arc().as_ref()
    }
}

impl<T: ?Sized> From<HxRc<T>> for HxDynRef<T> {
    #[inline]
    fn from(value: HxRc<T>) -> Self {
        Self(Some(value))
    }
}

impl<T: ?Sized> HxDynRef<T> {
    #[inline]
    pub fn as_arc_opt(&self) -> Option<&HxRc<T>> {
        self.0.as_ref()
    }
}

#[cfg(test)]
mod tests {
    use super::HxRef;

    #[test]
    fn get_value_releases_the_read_lock_before_a_later_write_in_the_same_expression() {
        let cell = HxRef::new(6);
        let total = cell.get_value() + {
            *cell.borrow_mut() = 10;
            3
        };
        assert_eq!(total, 9);
        assert_eq!(cell.get_value(), 10);
    }
}
