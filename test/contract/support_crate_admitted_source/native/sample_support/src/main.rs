fn main() {
    let value = 7_i32;
    let _ = unsafe { std::ptr::read_volatile(&value) };
}
