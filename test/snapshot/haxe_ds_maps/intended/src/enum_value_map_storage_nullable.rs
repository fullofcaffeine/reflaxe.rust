/// `enum_value_map_storage_nullable` (portable nullable-string profile)
///
/// Typed storage helpers backing `haxe.ds.EnumValueMap` through `rust._internal.EnumValueMapStorageTools`; used when
/// Haxe `String` lowers to `hxrt::string::HxString`. Each map kind has its own helper module so a program only
/// compiles the helpers for map kinds that survive dead-code elimination.
#[derive(Debug)]
pub struct EnumValueMapStorageTools;

#[allow(non_snake_case)]
impl EnumValueMapStorageTools {
    pub fn enumValueMapSet<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        map: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
        id: hxrt::string::HxString,
        key: K,
        value: V,
    ) {
        let mut storage = map.borrow_mut();
        storage.keys_map.insert(id.clone(), key);
        storage.values_map.insert(id, value);
    }

    pub fn enumValueMapGetCloned<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        map: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
        id: hxrt::string::HxString,
    ) -> Option<V> {
        map.borrow().values_map.get(&id).cloned()
    }

    pub fn enumValueMapExists<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        map: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
        id: hxrt::string::HxString,
    ) -> bool {
        map.borrow().values_map.contains_key(&id)
    }

    pub fn enumValueMapRemoveExists<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        map: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
        id: hxrt::string::HxString,
    ) -> bool {
        let mut storage = map.borrow_mut();
        let existed = storage.values_map.remove(&id).is_some();
        storage.keys_map.remove(&id);
        existed
    }

    pub fn enumValueMapKeysOwned<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        map: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
    ) -> hxrt::iter::Iter<K> {
        hxrt::iter::Iter::from_vec(map.borrow().keys_map.values().cloned().collect::<Vec<_>>())
    }

    pub fn enumValueMapValuesOwned<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        map: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
    ) -> hxrt::iter::Iter<V> {
        hxrt::iter::Iter::from_vec(
            map.borrow()
                .values_map
                .values()
                .cloned()
                .collect::<Vec<_>>(),
        )
    }

    pub fn enumValueMapKeyValuesOwned<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        map: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
    ) -> hxrt::iter::Iter<crate::HxRef<hxrt::anon::Anon>> {
        hxrt::iter::Iter::from_vec({
            let storage = map.borrow();
            storage
                .values_map
                .iter()
                .map(|(id, value)| {
                    hxrt::iter::key_value(storage.keys_map.get(id).unwrap().clone(), value.clone())
                })
                .collect::<Vec<_>>()
        })
    }

    pub fn enumValueMapCloneInto<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        dst: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
        src: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
    ) {
        let source = src.borrow();
        let mut out = dst.borrow_mut();
        out.keys_map = source.keys_map.clone();
        out.values_map = source.values_map.clone();
    }

    pub fn enumValueMapDebugString<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        map: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
    ) -> String {
        {
            // Copied out first: a value's formatting may use this map (haxe_rust-f3dc).
            let snapshot = map.borrow().values_map.clone();
            format!("{:?}", snapshot)
        }
    }

    pub fn enumValueMapClear<
        K: Clone + Send + Sync + 'static + std::fmt::Debug,
        V: Clone + Send + Sync + 'static + std::fmt::Debug,
    >(
        map: crate::HxRef<crate::haxe_ds_enum_value_map::EnumValueMap<K, V>>,
    ) {
        let mut storage = map.borrow_mut();
        storage.keys_map.clear();
        storage.values_map.clear();
    }
}
