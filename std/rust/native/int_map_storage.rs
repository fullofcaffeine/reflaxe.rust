/// `int_map_storage` (all string profiles)
///
/// Typed storage helpers backing `haxe.ds.IntMap` through `rust._internal.IntMapStorageTools`; used when
/// its code does not depend on how Haxe `String` lowers. Each map kind has its own helper module so a program only
/// compiles the helpers for map kinds that survive dead-code elimination.
#[derive(Debug)]
pub struct IntMapStorageTools;

#[allow(non_snake_case)]
impl IntMapStorageTools {
    pub fn intMapSet<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
        key: i32,
        value: V,
    ) {
        map.borrow_mut().h.insert(key, value);
    }

    pub fn intMapGetCloned<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
        key: i32,
    ) -> Option<V> {
        map.borrow().h.get(&key).cloned()
    }

    pub fn intMapExists<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
        key: i32,
    ) -> bool {
        map.borrow().h.contains_key(&key)
    }

    pub fn intMapRemoveExists<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
        key: i32,
    ) -> bool {
        map.borrow_mut().h.remove(&key).is_some()
    }

    pub fn intMapKeysOwned<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
    ) -> hxrt::iter::Iter<i32> {
        hxrt::iter::Iter::from_vec(map.borrow().h.keys().cloned().collect::<Vec<_>>())
    }

    pub fn intMapValuesOwned<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
    ) -> hxrt::iter::Iter<V> {
        hxrt::iter::Iter::from_vec(map.borrow().h.values().cloned().collect::<Vec<_>>())
    }

    pub fn intMapKeyValuesOwned<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
    ) -> hxrt::iter::Iter<crate::HxRef<hxrt::anon::Anon>> {
        hxrt::iter::Iter::from_vec(
            map.borrow()
                .h
                .iter()
                .map(|(k, v)| hxrt::iter::key_value(*k, v.clone()))
                .collect::<Vec<_>>(),
        )
    }

    pub fn intMapCloneInto<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        dst: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
        src: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
    ) {
        dst.borrow_mut().h = src.borrow().h.clone();
    }

    pub fn intMapDebugString<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
    ) -> String {
        {
            // Copied out first: a value's formatting may use this map (haxe_rust-f3dc).
            let snapshot = map.borrow().h.clone();
            format!("{:?}", snapshot)
        }
    }

    pub fn intMapClear<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_int_map::IntMap<V>>,
    ) {
        map.borrow_mut().h.clear();
    }
}
