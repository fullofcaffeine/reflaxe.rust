pub struct Api;

impl Api {
    pub fn answer() -> i32 {
        cfg_if::cfg_if! {
            if #[cfg(unix)] {
                42
            } else {
                42
            }
        }
    }
}
