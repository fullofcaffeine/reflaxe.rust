fn main() {
    unsafe {
        std::ptr::read_volatile(&0);
    }
}
