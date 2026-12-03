pub struct Int64DynamicTools;

impl Int64DynamicTools {
    pub fn is_int64(value: hxrt::dynamic::Dynamic) -> bool {
        value.downcast_ref::<i64>().is_some()
    }
}
