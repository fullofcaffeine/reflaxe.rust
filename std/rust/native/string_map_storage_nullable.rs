/// `string_map_storage_nullable` (portable nullable-string profile)
///
/// Typed storage helpers backing `haxe.ds.StringMap` through `rust._internal.StringMapStorageTools`; used when
/// Haxe `String` lowers to `hxrt::string::HxString`. Each map kind has its own helper module so a program only
/// compiles the helpers for map kinds that survive dead-code elimination.
#[derive(Debug)]
pub struct StringMapStorageTools;

#[allow(non_snake_case)]
impl StringMapStorageTools {
    pub fn stringMapSet<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
        key: hxrt::string::HxString,
        value: V,
    ) {
        map.borrow_mut().h.insert(key, value);
    }

    pub fn stringMapGetCloned<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
        key: hxrt::string::HxString,
    ) -> Option<V> {
        map.borrow().h.get(&key).cloned()
    }

    pub fn stringMapExists<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
        key: hxrt::string::HxString,
    ) -> bool {
        map.borrow().h.contains_key(&key)
    }

    pub fn stringMapRemoveExists<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
        key: hxrt::string::HxString,
    ) -> bool {
        map.borrow_mut().h.remove(&key).is_some()
    }

    pub fn stringMapKeysOwned<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
    ) -> hxrt::iter::Iter<hxrt::string::HxString> {
        hxrt::iter::Iter::from_vec(map.borrow().h.keys().cloned().collect::<Vec<_>>())
    }

    pub fn stringMapValuesOwned<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
    ) -> hxrt::iter::Iter<V> {
        hxrt::iter::Iter::from_vec(map.borrow().h.values().cloned().collect::<Vec<_>>())
    }

    pub fn stringMapKeyValuesOwned<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
    ) -> hxrt::iter::Iter<crate::HxRef<hxrt::anon::Anon>> {
        hxrt::iter::Iter::from_vec(
            map.borrow()
                .h
                .iter()
                .map(|(k, v)| hxrt::iter::key_value(k.clone(), v.clone()))
                .collect::<Vec<_>>(),
        )
    }

    pub fn stringMapCloneInto<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        dst: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
        src: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
    ) {
        dst.borrow_mut().h = src.borrow().h.clone();
    }

    pub fn stringMapDebugString<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
    ) -> String {
        {
            // Copied out first: a value's formatting may use this map (haxe_rust-f3dc).
            let snapshot = map.borrow().h.clone();
            format!("{:?}", snapshot)
        }
    }

    pub fn stringMapClear<V: Clone + Send + Sync + 'static + std::fmt::Debug>(
        map: crate::HxRef<crate::haxe_ds_string_map::StringMap<V>>,
    ) {
        map.borrow_mut().h.clear();
    }
}
