/// Converts a value of a type parameter to `Dynamic` as its concrete type converts.
pub trait HxBox: Clone + Send + Sync + 'static {
    fn hx_box(self) -> hxrt::dynamic::Dynamic;
    fn hx_store(self) -> hxrt::dynamic::Dynamic {
        self.hx_box()
    }
    fn hx_read(record: &hxrt::anon::Anon, key: &str) -> Self;
    const ELEMENTS: hxrt::untyped_array::Elements<Self> =
        hxrt::untyped_array::Elements::of(Self::hx_box, hxrt::untyped_array::misfit);
    const ARRAY: hxrt::dynamic::PayloadOps = hxrt::dynamic::PayloadOps::array(&Self::ELEMENTS);
}

impl<T: HxBox> HxBox for Option<T> {
    fn hx_box(self) -> hxrt::dynamic::Dynamic {
        match self {
            Some(value) => value.hx_box(),
            None => hxrt::dynamic::Dynamic::null(),
        }
    }
    fn hx_read(record: &hxrt::anon::Anon, key: &str) -> Self {
        {
            let value = record.get_dyn(key);
            match value.downcast_ref::<Self>() {
                Some(stored) => stored.clone(),
                None => {
                    if value.is_null() {
                        None
                    } else {
                        Some(T::hx_read(record, key))
                    }
                }
            }
        }
    }
    fn hx_store(self) -> hxrt::dynamic::Dynamic {
        match self {
            Some(value) => value.hx_store(),
            None => hxrt::dynamic::Dynamic::null(),
        }
    }
}

impl HxBox for crate::HxRef<crate::key::Key> {
    fn hx_box(self) -> hxrt::dynamic::Dynamic {
        hxrt::dynamic::from_ref_with_type_id(self, 0x93403458u32)
    }
    fn hx_read(record: &hxrt::anon::Anon, key: &str) -> Self {
        record.get_ref::<Self>(key)
    }
}

impl HxBox for crate::e::E {
    fn hx_box(self) -> hxrt::dynamic::Dynamic {
        hxrt::dynamic::from_value_with_type_id(self, 0x78d4635cu32)
    }
    fn hx_read(record: &hxrt::anon::Anon, key: &str) -> Self {
        record.get::<Self>(key)
    }
}

impl<T: crate::hx_box::HxBox> HxBox for hxrt::array::Array<T> {
    fn hx_box(self) -> hxrt::dynamic::Dynamic {
        hxrt::dynamic::from_open_array(self, &<T as crate::hx_box::HxBox>::ARRAY)
    }
    fn hx_read(record: &hxrt::anon::Anon, key: &str) -> Self {
        record.get_ref::<Self>(key)
    }
}

impl HxBox for hxrt::dynamic::Dynamic {
    fn hx_box(self) -> hxrt::dynamic::Dynamic {
        self
    }
    fn hx_read(record: &hxrt::anon::Anon, key: &str) -> Self {
        record.get_dyn(key)
    }
}

impl HxBox for i32 {
    fn hx_box(self) -> hxrt::dynamic::Dynamic {
        hxrt::dynamic::from(self)
    }
    fn hx_read(record: &hxrt::anon::Anon, key: &str) -> Self {
        record.get::<Self>(key)
    }
}
