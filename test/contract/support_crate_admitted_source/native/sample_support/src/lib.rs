mod platform;

pub struct Api;

impl Api {
    pub fn answer() -> i32 {
        if platform::supported() {
            audited_read(42)
        } else {
            0
        }
    }
}

fn audited_read(value: i32) -> i32 {
    // This reduced unsafe block proves that the generated application keeps
    // unsafe forbidden while a separately reviewed crate can own it.
    unsafe { std::ptr::read_volatile(&value) }
}
