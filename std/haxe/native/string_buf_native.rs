//! The growing text of a Haxe `StringBuf` that is passed around, stored or captured.

/// Appending reuses the space of the Rust `String`, so a buffer grows in linear time.
/// It counts its characters as it grows, because Haxe code asks for the length in loops.
#[derive(Debug, Default)]
pub struct Text {
    text: String,
    count: i32,
}

impl Text {
    fn push(&mut self, added: &str) {
        self.text.push_str(added);
        self.count += hxrt::string::len(added);
    }
}

#[derive(Debug)]
pub struct StringBufNative;

impl StringBufNative {
    pub fn create() -> crate::HxRef<Text> {
        crate::HxRef::new(Text::default())
    }

    pub fn push<S: AsRef<str>>(buffer: &crate::HxRef<Text>, text: &S) {
        buffer.borrow_mut().push(text.as_ref());
    }

    pub fn push_char(buffer: &crate::HxRef<Text>, code: i32) {
        buffer
            .borrow_mut()
            .push(&hxrt::string::from_char_code(code));
    }

    pub fn length(buffer: &crate::HxRef<Text>) -> i32 {
        buffer.borrow().count
    }

    pub fn text(buffer: &crate::HxRef<Text>) -> String {
        buffer.borrow().text.clone()
    }
}
