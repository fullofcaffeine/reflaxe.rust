//! The growing text of a Haxe `StringBuf` that is passed around, stored or captured.

/// Appending reuses the space of the Rust `String`, so a buffer grows in linear time.
#[derive(Debug, Default)]
pub struct Text(String);

#[derive(Debug)]
pub struct StringBufNative;

impl StringBufNative {
    pub fn create() -> crate::HxRef<Text> {
        crate::HxRef::new(Text::default())
    }

    pub fn push<S: AsRef<str>>(buffer: &crate::HxRef<Text>, text: &S) {
        buffer.borrow_mut().0.push_str(text.as_ref());
    }

    pub fn push_char(buffer: &crate::HxRef<Text>, code: i32) {
        buffer
            .borrow_mut()
            .0
            .push_str(&hxrt::string::from_char_code(code));
    }

    pub fn length(buffer: &crate::HxRef<Text>) -> i32 {
        hxrt::string::len(&buffer.borrow().0)
    }

    pub fn text(buffer: &crate::HxRef<Text>) -> String {
        buffer.borrow().0.clone()
    }
}
