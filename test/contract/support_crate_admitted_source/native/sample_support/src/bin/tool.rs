fn main() {
    let value = 11_i32;
    let _ = unsafe { std::ptr::read_volatile(&value) };
}
