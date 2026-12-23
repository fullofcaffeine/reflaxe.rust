use std::sync::Arc;

use crate::cell::{HxDynRef, HxRc, HxRef};

/// `hxrt::hxref`
///
/// Tiny helpers for the Rust representation of Haxe "object references".
///
/// Why
/// - reflaxe.rust represents Haxe class instances as `HxRef<T>` (currently `Arc<...>`), so values can
///   safely cross OS-thread boundaries when `sys.thread.*` is used.
/// - Some stdlib containers (e.g. `haxe.ds.ObjectMap`) need a stable, identity-based key derived from
///   the underlying reference.
///
/// What
/// - `HxRefLike`: a trait implemented for `Arc<T>` that can produce a stable pointer identity.
/// - `ptr_id`: a small helper returning a hex string id for any `HxRefLike`.
///
/// How
/// - `ptr_usize()` uses `Arc::as_ptr` to obtain a stable address for the allocation backing the `Arc`.
/// - `ptr_id()` formats it as a hex string (no `0x` prefix) for convenient use as a map key.
pub trait HxRefLike {
    fn ptr_usize(&self) -> usize;
}

/// A Haxe reference carrier that has a null value: `HxRef`, `HxDynRef` and `Array`.
///
/// `Dynamic::from_ref` stores a null reference as the `Dynamic` null (haxe_rust-gs1p), so a typed
/// read of a stored reference, such as `Anon::get_ref`, uses this to give back the typed null.
pub trait HxNullRef: Sized {
    fn hx_null() -> Self;

    /// Reads a stored value that was boxed in another form of the same reference.
    ///
    /// A record can be written through one type and read through another: `{m: shape}` stores a
    /// required interface value (`HxRc<dyn Shape>`), and a variable typed `{m:Null<Shape>}` reads the
    /// field as the nullable `HxDynRef<dyn Shape>` (haxe_rust-kgfn). An object can also be stored as one of
    /// its classes and read as another one; then it converts itself (haxe_rust-j36d).
    #[inline]
    fn hx_from_other_form(_value: &crate::dynamic::Dynamic) -> Option<Self> {
        None
    }
}

impl<T: 'static> HxNullRef for HxRef<T> {
    #[inline]
    fn hx_null() -> Self {
        HxRef::null()
    }

    fn hx_from_other_form(value: &crate::dynamic::Dynamic) -> Option<Self> {
        value.converted_object()
    }
}

impl<T: ?Sized + 'static> HxNullRef for HxDynRef<T>
where
    HxRc<T>: Send + Sync,
{
    #[inline]
    fn hx_null() -> Self {
        HxDynRef::null()
    }

    fn hx_from_other_form(value: &crate::dynamic::Dynamic) -> Option<Self> {
        value
            .downcast_ref::<HxRc<T>>()
            .cloned()
            .or_else(|| value.converted_object())
            .map(HxDynRef::new)
    }
}

/// A required interface or subclassed value. Rust has no null for it, so reading null throws a catchable
/// "Null Access". A record field written through a nullable type holds the nullable form (haxe_rust-rehc).
impl<T: ?Sized + 'static> HxNullRef for HxRc<T>
where
    HxRc<T>: Send + Sync,
{
    #[cold]
    fn hx_null() -> Self {
        crate::exception::throw(crate::dynamic::from(String::from("Null Access")))
    }

    fn hx_from_other_form(value: &crate::dynamic::Dynamic) -> Option<Self> {
        match value.downcast_ref::<HxDynRef<T>>() {
            Some(nullable) => nullable.as_arc_opt().cloned(),
            None => value.converted_object(),
        }
    }
}

impl<T: ?Sized> HxRefLike for Arc<T> {
    fn ptr_usize(&self) -> usize {
        Arc::as_ptr(self) as *const () as usize
    }
}

impl<T> HxRefLike for HxRef<T> {
    fn ptr_usize(&self) -> usize {
        match self.as_arc_opt() {
            Some(rc) => Arc::as_ptr(rc) as *const () as usize,
            None => 0,
        }
    }
}

impl<T: ?Sized> HxRefLike for HxDynRef<T> {
    fn ptr_usize(&self) -> usize {
        match self.as_arc_opt() {
            Some(rc) => Arc::as_ptr(rc) as *const () as usize,
            None => 0,
        }
    }
}

#[inline]
pub fn ptr_eq<A: HxRefLike, B: HxRefLike>(a: &A, b: &B) -> bool {
    a.ptr_usize() == b.ptr_usize()
}

pub fn ptr_id<K: HxRefLike>(key: &K) -> String {
    format!("{:x}", key.ptr_usize())
}
