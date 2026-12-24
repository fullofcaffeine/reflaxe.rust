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

    /// The reference that an object stores in the slot given to `convert` (`HxToString::__hx_convert`).
    #[inline]
    fn hx_converted(_convert: impl FnOnce(&mut dyn std::any::Any) -> bool) -> Option<Self> {
        None
    }
}

/// `cast(value, T)` between two class or interface types: the same object as a `T` (haxe_rust-h906).
///
/// The object converts itself, because only its own class knows its supertypes. An object that is not a `T`
/// throws a catchable Haxe exception. Null stays null; a `T` without null throws "Null Access".
#[inline]
pub fn cast_ref<S, T>(value: &S) -> T
where
    S: crate::dynamic::HxToString + HxRefLike + 'static,
    T: HxNullRef,
{
    if value.ptr_usize() == 0 {
        return T::hx_null();
    }
    T::hx_converted(|slot| value.__hx_convert(slot))
        .unwrap_or_else(|| crate::dynamic::cast_failure(value.__hx_to_string()))
}

/// `Std.downcast(value, T)`: like `cast_ref`, but an object that is not a `T` gives null.
#[inline]
pub fn downcast<S, T>(value: &S) -> T
where
    S: crate::dynamic::HxToString + HxRefLike + 'static,
    T: HxNullRef,
{
    if value.ptr_usize() == 0 {
        return T::hx_null();
    }
    T::hx_converted(|slot| value.__hx_convert(slot)).unwrap_or_else(T::hx_null)
}

fn filled<T: 'static>(convert: impl FnOnce(&mut dyn std::any::Any) -> bool) -> Option<T> {
    let mut slot: Option<T> = None;
    convert(&mut slot);
    slot
}

impl<T: 'static> HxNullRef for HxRef<T> {
    #[inline]
    fn hx_null() -> Self {
        HxRef::null()
    }

    fn hx_from_other_form(value: &crate::dynamic::Dynamic) -> Option<Self> {
        value.converted_object().or_else(|| {
            // An untyped object read as a record is a view of that object (haxe_rust-xd1s). So is a string or
            // an array: Haxe types `rows[0].length` on an untyped `rows` as a read from a record.
            let mut slot: Option<Self> = None;
            let record = (&mut slot as &mut dyn std::any::Any)
                .downcast_mut::<Option<HxRef<crate::anon::Anon>>>()?;
            if value.is_class_instance() || value.is_text_or_array() {
                *record = Some(crate::anon::Anon::view(value.clone()));
            }
            slot
        })
    }

    fn hx_converted(convert: impl FnOnce(&mut dyn std::any::Any) -> bool) -> Option<Self> {
        filled(convert)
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

    fn hx_converted(convert: impl FnOnce(&mut dyn std::any::Any) -> bool) -> Option<Self> {
        filled(convert).map(HxDynRef::new)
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

    fn hx_converted(convert: impl FnOnce(&mut dyn std::any::Any) -> bool) -> Option<Self> {
        filled(convert)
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
