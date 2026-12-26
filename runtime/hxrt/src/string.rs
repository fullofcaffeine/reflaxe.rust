use std::cmp::Ordering;
use std::hash::{Hash, Hasher};
use std::sync::{Arc, OnceLock};

/// Nullable Haxe `String` representation.
///
/// Why
/// - In Haxe, `String` is a reference type and can be `null` by default.
/// - Rust's `String` is an owned value and cannot represent `null` without a wrapper.
/// - Haxe strings are immutable, so every copy of a Haxe string may share one buffer. Portable code
///   copies strings constantly (array reads, field reads, arguments, map keys, captures), and an
///   owned `String` made each copy that keeps its source alive allocate and copy the text
///   (haxe_rust-j7q4).
///
/// What
/// - Wraps `Option<Arc<str>>`: shared, immutable text. A copy is a reference-count increment, and
///   no copy can change the text another copy sees, which is exactly Haxe's string semantics.
/// - `Default` is `null`, so uninitialized locals/fields match Haxe semantics.
/// - Equality, ordering, hashing, `Debug`, `Display`, and serde give the same results as the former
///   `Option<String>` field: they all compare or print the text.
///
/// How
/// - Building from an owned `String` copies the text once into the shared buffer (`Arc<str>` keeps
///   its counts beside the text); building from `&str` allocates once, as before.
/// - `marks` makes reading by position fast (haxe_rust-u4lg); see `TextMarks`.
/// - `as_str()` throws a catchable Haxe exception on null dereference ("Null Access").
/// - `to_haxe_string()` matches `Std.string` behavior: null becomes `"null"`.
///
/// Why generated code cannot do this alone (runtime-helper austerity rule)
/// - Whether a copy outlives or aliases its source is a run-time fact: strings flow through shared
///   arrays, object fields, `Dynamic`, closures, and other threads, where the compiler cannot prove
///   a single owner. Shared ownership of the text is that run-time state. `Arc`, not `Rc`, because
///   `Dynamic` payloads and closures must be `Send + Sync`.
/// - Where the compiler can prove a string is unshared it should still emit borrowed `&str` or an
///   owned Rust `String` (metal always uses plain `String`); this type only makes the remaining
///   copies cheap.
#[derive(Clone, Default)]
pub struct HxString {
    text: Option<Arc<str>>,
    marks: Option<Arc<OnceLock<TextMarks>>>,
}

/// A text with more bytes than this has its positions prepared; reading a shorter one just walks it.
const SHORT_TEXT: usize = 64;

/// The number of characters from one mark to the next.
const MARK_STEP: usize = 64;

/// Where the characters of a long text are.
///
/// Why
/// - Haxe reads text by the position of a character: `while (i < s.length) s.charCodeAt(i++)`. UTF-8 characters
///   have different sizes, so each such step walked the text from its start, and a parser took quadratic time.
///
/// What
/// - `HxString` has marks only when its text is long and not plain ASCII. In long text without marks the position
///   of a character is the position of its byte.
///
/// How
/// - `starts` holds the byte position of every 64th character. A read walks at most 63 characters from there.
/// - The first read by position finds them, and all copies of the string share them.
struct TextMarks {
    starts: Box<[usize]>,
    count: usize,
}

impl TextMarks {
    fn of(text: &str) -> Self {
        let mut starts = Vec::new();
        let mut count = 0;
        for (byte, _) in text.char_indices() {
            if count % MARK_STEP == 0 {
                starts.push(byte);
            }
            count += 1;
        }
        Self {
            starts: starts.into_boxed_slice(),
            count,
        }
    }
}

/// A borrowed text with what is known about the positions of its characters.
#[derive(Clone, Copy)]
pub struct TextView<'a> {
    text: &'a str,
    marks: Marks<'a>,
}

#[derive(Clone, Copy)]
enum Marks<'a> {
    Unknown,
    Ascii,
    Found(&'a TextMarks),
}

impl TextView<'_> {
    /// The number of characters.
    fn count(&self) -> usize {
        match self.marks {
            Marks::Unknown => self.text.chars().count(),
            Marks::Ascii => self.text.len(),
            Marks::Found(marks) => marks.count,
        }
    }

    /// The byte position of character `index`, or the end of the text.
    fn byte_at(&self, index: usize) -> usize {
        let (from, steps) = match self.marks {
            Marks::Unknown => (0, index),
            Marks::Ascii => return index.min(self.text.len()),
            Marks::Found(marks) => match marks.starts.get(index / MARK_STEP) {
                Some(start) => (*start, index % MARK_STEP),
                None => return self.text.len(),
            },
        };
        self.text[from..]
            .char_indices()
            .nth(steps)
            .map_or(self.text.len(), |(byte, _)| from + byte)
    }

    /// The position of the character that starts at `byte`.
    fn index_of_byte(&self, byte: usize) -> usize {
        match self.marks {
            Marks::Unknown => self.text[..byte].chars().count(),
            Marks::Ascii => byte,
            Marks::Found(marks) => {
                let mark = marks.starts.partition_point(|start| *start <= byte) - 1;
                mark * MARK_STEP + self.text[marks.starts[mark]..byte].chars().count()
            }
        }
    }

    fn char_at(&self, index: i32) -> Option<char> {
        let index = usize::try_from(index).ok()?;
        self.text[self.byte_at(index)..].chars().next()
    }
}

/// Text that the functions of this module read: Rust text, or `HxString`, which knows its positions.
pub trait HaxeText {
    fn view(&self) -> TextView<'_>;
}

impl HaxeText for str {
    #[inline]
    fn view(&self) -> TextView<'_> {
        TextView {
            text: self,
            marks: Marks::Unknown,
        }
    }
}

impl HaxeText for String {
    #[inline]
    fn view(&self) -> TextView<'_> {
        self.as_str().view()
    }
}

impl HaxeText for HxString {
    #[inline]
    fn view(&self) -> TextView<'_> {
        let text = self.as_str();
        let marks = match &self.marks {
            Some(marks) => Marks::Found(marks.get_or_init(|| TextMarks::of(text))),
            None if text.len() > SHORT_TEXT || text.is_ascii() => Marks::Ascii,
            None => Marks::Unknown,
        };
        TextView { text, marks }
    }
}

impl<T: HaxeText + ?Sized> HaxeText for &T {
    #[inline]
    fn view(&self) -> TextView<'_> {
        (**self).view()
    }
}

impl std::fmt::Debug for HxString {
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.debug_tuple("HxString").field(&self.text).finish()
    }
}

impl PartialEq for HxString {
    #[inline]
    fn eq(&self, other: &Self) -> bool {
        self.text == other.text
    }
}

impl Eq for HxString {}

impl PartialOrd for HxString {
    #[inline]
    fn partial_cmp(&self, other: &Self) -> Option<Ordering> {
        Some(self.cmp(other))
    }
}

impl Ord for HxString {
    #[inline]
    fn cmp(&self, other: &Self) -> Ordering {
        self.text.cmp(&other.text)
    }
}

impl Hash for HxString {
    #[inline]
    fn hash<H: Hasher>(&self, state: &mut H) {
        self.text.hash(state);
    }
}

impl HxString {
    #[inline]
    pub fn new(s: String) -> Self {
        Self::shared(Arc::from(s))
    }

    #[inline]
    fn shared(text: Arc<str>) -> Self {
        let marks = if text.len() > SHORT_TEXT && !text.is_ascii() {
            Some(Arc::default())
        } else {
            None
        };
        Self {
            text: Some(text),
            marks,
        }
    }

    #[inline]
    pub fn null() -> Self {
        Self::default()
    }

    #[inline]
    pub fn is_null(&self) -> bool {
        self.text.is_none()
    }

    #[inline]
    pub fn is_some(&self) -> bool {
        self.text.is_some()
    }

    #[inline]
    pub fn as_deref(&self) -> Option<&str> {
        self.text.as_deref()
    }

    #[inline]
    pub fn as_str(&self) -> &str {
        match &self.text {
            Some(s) => s,
            None => crate::exception::null_access(),
        }
    }

    /// This string, for a call whose arguments must not run when it is null.
    #[inline]
    pub fn present(&self) -> &Self {
        if self.text.is_none() {
            crate::exception::null_access();
        }
        self
    }

    #[inline]
    pub fn to_haxe_string(&self) -> String {
        match &self.text {
            Some(s) => String::from(&**s),
            None => String::from("null"),
        }
    }
}

impl From<&str> for HxString {
    #[inline]
    fn from(value: &str) -> Self {
        Self::shared(Arc::from(value))
    }
}

impl From<String> for HxString {
    #[inline]
    fn from(value: String) -> Self {
        Self::new(value)
    }
}

impl From<Option<String>> for HxString {
    #[inline]
    fn from(value: Option<String>) -> Self {
        value.map_or_else(Self::null, Self::new)
    }
}

impl From<Option<HxString>> for HxString {
    #[inline]
    fn from(value: Option<HxString>) -> Self {
        match value {
            Some(v) => v,
            None => HxString::null(),
        }
    }
}

impl AsRef<str> for HxString {
    #[inline]
    fn as_ref(&self) -> &str {
        self.as_str()
    }
}

impl std::ops::Deref for HxString {
    type Target = str;

    #[inline]
    fn deref(&self) -> &Self::Target {
        self.as_str()
    }
}

impl std::fmt::Display for HxString {
    /// Writes the text itself (or `null`) without a temporary copy. Like the former
    /// `write!(f, "{}", self.to_haxe_string())`, this ignores width and padding flags.
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        f.write_str(self.as_deref().unwrap_or("null"))
    }
}

impl serde::Serialize for HxString {
    fn serialize<S>(&self, serializer: S) -> Result<S::Ok, S::Error>
    where
        S: serde::Serializer,
    {
        serde::Serialize::serialize(&self.as_deref(), serializer)
    }
}

impl<'de> serde::Deserialize<'de> for HxString {
    fn deserialize<D>(deserializer: D) -> Result<Self, D::Error>
    where
        D: serde::Deserializer<'de>,
    {
        let value = <Option<String> as serde::Deserialize<'de>>::deserialize(deserializer)?;
        Ok(HxString::from(value))
    }
}

/// Skips the leading whitespace that Haxe's `Std.parseInt` and `Std.parseFloat` accept.
///
/// Haxe counts only space, horizontal tab, newline, vertical tab, form feed, and carriage
/// return (`haxe/tests/unit/src/unit/teststd/TestStd.hx`). Rust's `trim_start` would also skip
/// Unicode spaces such as U+00A0, which Haxe treats as text.
fn skip_haxe_leading_space(s: &str) -> &str {
    s.trim_start_matches(|c: char| c == ' ' || ('\u{9}'..='\u{d}').contains(&c))
}

/// Haxe `Std.parseFloat`.
///
/// Why
/// - Rust's `str::parse::<f64>()` requires the whole string to be a number and accepts `inf` and
///   `nan`. Haxe parses the longest decimal prefix: `"12 x"` is 12 and `"6e"` is 6.
///
/// What
/// - Skips leading Haxe whitespace, then reads an optional sign, digits, an optional fraction, and
///   an exponent only when at least one exponent digit follows.
/// - Returns NaN when the prefix has no digit before the exponent. Hexadecimal, `inf`, and `nan`
///   text read as their decimal prefix or NaN, as on the other Haxe targets.
///
/// How
/// - Scans the prefix by bytes (every accepted character is ASCII), then lets Rust's correctly
///   rounding parser convert exactly that slice, so overflow gives an infinity and underflow zero.
pub fn parse_float(s: &str) -> f64 {
    let s = skip_haxe_leading_space(s);
    let bytes = s.as_bytes();
    let digits_from = |mut index: usize| {
        while index < bytes.len() && bytes[index].is_ascii_digit() {
            index += 1;
        }
        index
    };

    let mut end = 0usize;
    if matches!(bytes.first(), Some(b'+') | Some(b'-')) {
        end = 1;
    }
    let integer_end = digits_from(end);
    let mut saw_digit = integer_end > end;
    end = integer_end;
    if bytes.get(end) == Some(&b'.') {
        let fraction_end = digits_from(end + 1);
        saw_digit |= fraction_end > end + 1;
        end = fraction_end;
    }
    if !saw_digit {
        return f64::NAN;
    }
    if matches!(bytes.get(end), Some(b'e') | Some(b'E')) {
        let mut exponent = end + 1;
        if matches!(bytes.get(exponent), Some(b'+') | Some(b'-')) {
            exponent += 1;
        }
        let exponent_end = digits_from(exponent);
        if exponent_end > exponent {
            end = exponent_end;
        }
    }
    s[..end].parse::<f64>().unwrap_or(f64::NAN)
}

/// Haxe `Std.parseFloat` on a `String` that may be null: null gives NaN.
#[inline]
pub fn parse_float_nullable(s: Option<&str>) -> f64 {
    s.map_or(f64::NAN, parse_float)
}

/// Haxe `Std.parseInt` on a `String` that may be null: null gives null.
#[inline]
pub fn parse_int_nullable(s: Option<&str>) -> Option<i32> {
    s.and_then(parse_int)
}

/// Haxe `Std.parseInt`.
///
/// Why
/// - Rust's `str::parse::<i32>()` requires the whole string to be an integer.
/// - Haxe parses a leading integer prefix, accepts leading Haxe whitespace (see
///   `skip_haxe_leading_space`) and a sign, supports `0x`/`0X`,
///   and returns `null` rather than throwing when no prefix or an overflow is encountered.
///
/// What
/// - Returns `Some(i32)` for the parsed prefix and `None` for Haxe `null`.
/// - Stops at the first non-digit for decimal and the first non-hex digit for hexadecimal.
///
/// How
/// - Accumulates into `i64` and checks the signed `i32` bound while parsing, so overflow is
///   fail-closed instead of relying on wrapping casts.
pub fn parse_int(s: &str) -> Option<i32> {
    let s = skip_haxe_leading_space(s);
    if s.is_empty() {
        return None;
    }

    let bytes = s.as_bytes();
    let mut index = 0usize;
    let mut negative = false;
    match bytes[index] {
        b'-' => {
            negative = true;
            index += 1;
        }
        b'+' => {
            index += 1;
        }
        _ => {}
    }

    if index >= bytes.len() {
        return None;
    }

    let radix = if index + 1 < bytes.len()
        && bytes[index] == b'0'
        && (bytes[index + 1] == b'x' || bytes[index + 1] == b'X')
    {
        index += 2;
        16i64
    } else {
        10i64
    };

    let mut value = 0i64;
    let mut saw_digit = false;
    let limit = if negative {
        i32::MAX as i64 + 1
    } else {
        i32::MAX as i64
    };

    while index < bytes.len() {
        let digit = match bytes[index] {
            b'0'..=b'9' => (bytes[index] - b'0') as i64,
            b'a'..=b'f' if radix == 16 => (bytes[index] - b'a') as i64 + 10,
            b'A'..=b'F' if radix == 16 => (bytes[index] - b'A') as i64 + 10,
            _ => break,
        };

        if digit >= radix {
            break;
        }

        saw_digit = true;
        value = value * radix + digit;
        if value > limit {
            return None;
        }
        index += 1;
    }

    if !saw_digit {
        return None;
    }

    if negative {
        if value == i32::MAX as i64 + 1 {
            Some(i32::MIN)
        } else {
            Some(-(value as i32))
        }
    } else {
        Some(value as i32)
    }
}

#[inline]
pub fn len<S: HaxeText + ?Sized>(s: &S) -> i32 {
    s.view().count() as i32
}

#[inline]
pub fn char_at<S: HaxeText + ?Sized>(s: &S, index: i32) -> String {
    s.view()
        .char_at(index)
        .map(|c| c.to_string())
        .unwrap_or_default()
}

/// Haxe `String.charCodeAt(index)`.
///
/// Returns `None` for out-of-bounds indices.
///
/// Note: reflaxe.rust currently treats indices as Unicode scalar indices (`char`), which matches
/// the rest of `hxrt::string` helpers used by upstream stdlib (ASCII-heavy paths like Base64
/// are unaffected).
#[inline]
pub fn char_code_at<S: HaxeText + ?Sized>(s: &S, index: i32) -> Option<i32> {
    s.view().char_at(index).map(|c| c as u32 as i32)
}

/// Haxe-like `substr(pos, ?len)` on Unicode scalar indices.
pub fn substr<S: HaxeText + ?Sized>(s: &S, pos: i32, length: Option<i32>) -> String {
    let view = s.view();
    let total = view.count() as i32;
    let start = if pos < 0 {
        pos.saturating_add(total).max(0)
    } else {
        pos.min(total)
    };
    let end = match length {
        None => total,
        // A negative length counts from the end, as Haxe's own `Base64.decode` expects.
        Some(l) if l < 0 => total.saturating_add(l),
        Some(l) => start.saturating_add(l).min(total),
    };
    piece(view, start, end).to_string()
}

/// The text from character `start` to `end`; empty when `end` is not after `start`.
fn piece(view: TextView<'_>, start: i32, end: i32) -> &str {
    if end <= start {
        return "";
    }
    &view.text[view.byte_at(start as usize)..view.byte_at(end as usize)]
}

/// Haxe-like `substring(start, ?end)` on Unicode scalar indices: negative positions become 0, both are
/// clamped to the length, and they are swapped when `start > end`.
pub fn substring<S: HaxeText + ?Sized>(s: &S, start: i32, end: Option<i32>) -> String {
    let view = s.view();
    let total = view.count() as i32;
    let from = start.clamp(0, total);
    let to = end.unwrap_or(total).clamp(0, total);
    piece(view, from.min(to), from.max(to)).to_string()
}

#[inline]
pub fn to_lower_case(s: &str) -> String {
    s.to_lowercase()
}

pub fn index_of<S: HaxeText + ?Sized>(s: &S, sub: &str, from_index: Option<i32>) -> i32 {
    let view = s.view();
    let from = from_index.unwrap_or(0).max(0) as usize;
    if from > view.count() {
        return -1;
    }
    let start = view.byte_at(from);
    match view.text[start..].find(sub) {
        Some(found) => view.index_of_byte(start + found) as i32,
        None => -1,
    }
}

pub fn last_index_of<S: HaxeText + ?Sized>(s: &S, sub: &str, start_index: Option<i32>) -> i32 {
    let view = s.view();
    let total = view.count() as i32;
    if sub.is_empty() {
        return start_index.unwrap_or(total).clamp(0, total);
    }
    let start = start_index.unwrap_or(total).min(total);
    if start < 0 {
        return -1;
    }
    let end = view.byte_at((start + len(sub)) as usize);
    match view.text[..end].rfind(sub) {
        Some(found) => view.index_of_byte(found) as i32,
        None => -1,
    }
}

pub fn split(s: &str, delim: &str) -> crate::array::Array<String> {
    if delim.is_empty() {
        return crate::array::Array::from_vec(s.chars().map(|c| c.to_string()).collect());
    }
    crate::array::Array::from_vec(s.split(delim).map(|x| x.to_string()).collect())
}

/// `split` for portable strings: each field is copied once, straight into its shared buffer.
pub fn split_hx(s: &str, delim: &str) -> crate::array::Array<HxString> {
    if delim.is_empty() {
        let mut utf8 = [0u8; 4];
        return crate::array::Array::from_vec(
            s.chars()
                .map(|c| HxString::from(&*c.encode_utf8(&mut utf8)))
                .collect(),
        );
    }
    crate::array::Array::from_vec(s.split(delim).map(HxString::from).collect())
}

/// Haxe `String.fromCharCode(code)`.
///
/// Haxe's behavior for invalid values is "unspecified"; this runtime returns `""` for
/// negative values or code points outside the Unicode scalar range.
pub fn from_char_code(code: i32) -> String {
    if code < 0 {
        return String::new();
    }
    let u = code as u32;
    match char::from_u32(u) {
        Some(c) => c.to_string(),
        None => String::new(),
    }
}

/// `StringTools.fastCodeAt` helper that mirrors Haxe EOF behavior.
///
/// Why
/// - Haxe `String.charCodeAt` returns nullable values (`Null<Int>`), which is awkward at some
///   typed backend boundaries where callers need a concrete sentinel value.
/// - `StringTools.fastCodeAt` expects `-1` for out-of-bounds.
/// - Different contracts can pass either owned Rust `String` (metal) or `HxString` (portable);
///   this boundary accepts any `HaxeText` so both compile without callsite hacks.
#[inline]
pub fn fast_code_at_or_eof<S: HaxeText>(s: S, index: i32) -> i32 {
    char_code_at(&s, index).unwrap_or(-1)
}

/// `StringTools.hex` helper.
///
/// Why
/// - Keeps optional-digit formatting logic in runtime Rust and exposes a typed boundary to Haxe
///   without relying on code-injection snippets.
pub fn hex_upper(n: i32, digits: Option<i32>) -> String {
    let mut s = format!("{:X}", n as u32);
    let d = digits.unwrap_or(0);
    while d != 0 && len(s.as_str()) < d {
        s = format!("0{}", s);
    }
    s
}

#[cfg(test)]
mod tests {
    use super::{
        last_index_of, parse_float, parse_float_nullable, parse_int, parse_int_nullable, split_hx,
        HxString,
    };
    use std::collections::hash_map::DefaultHasher;
    use std::hash::{Hash, Hasher};

    fn hash_of<T: Hash>(value: &T) -> u64 {
        let mut hasher = DefaultHasher::new();
        value.hash(&mut hasher);
        hasher.finish()
    }

    // haxe_rust-j7q4: a copy of a Haxe string shares the text instead of allocating a new buffer.
    #[test]
    fn copies_share_one_buffer() {
        let original = HxString::from(String::from("shared text"));
        let copy = original.clone();
        assert_eq!(copy.as_str(), "shared text");
        assert!(std::ptr::eq(original.as_str(), copy.as_str()));
        // Text built separately is equal but not shared.
        let rebuilt = HxString::from("shared text");
        assert_eq!(rebuilt, original);
        assert!(!std::ptr::eq(rebuilt.as_str(), original.as_str()));
        // Values cross threads: Dynamic payloads and closures require Send + Sync.
        fn assert_send_sync<T: Send + Sync + 'static>() {}
        assert_send_sync::<HxString>();
        let reader = std::thread::spawn(move || copy.len());
        assert_eq!(reader.join().unwrap(), 11);
        assert_eq!(original.as_str(), "shared text");
    }

    // The expected answers are the former `Option<String>` representation's results.
    #[test]
    fn null_equality_order_hash_and_formatting_match_option_string() {
        let null = HxString::default();
        assert!(null.is_null() && !null.is_some());
        assert_eq!(null, HxString::null());
        assert_eq!(null.as_deref(), None);
        assert_eq!(null.to_haxe_string(), "null");
        assert_eq!(format!("{}", null), "null");
        assert_eq!(format!("{:?}", null), "HxString(None)");
        assert_eq!(HxString::from(None::<String>), null);
        assert_eq!(HxString::from(None::<HxString>), null);

        let text = HxString::from(Some(String::from("b")));
        assert_eq!(text.to_haxe_string(), "b");
        assert_eq!(format!("{:?}", text), "HxString(Some(\"b\"))");
        // Width flags were ignored before (`write!` of a temporary String) and still are.
        assert_eq!(format!("[{:>3}]", text), "[b]");

        let samples = [None, Some(""), Some("a"), Some("b"), Some("ab"), Some("é")];
        for left in samples {
            let hx_left = HxString::from(left.map(String::from));
            let old_left = left.map(String::from);
            assert_eq!(hash_of(&hx_left), hash_of(&old_left), "hash of {:?}", left);
            for right in samples {
                let hx_right = HxString::from(right.map(String::from));
                let old_right = right.map(String::from);
                assert_eq!(hx_left == hx_right, old_left == old_right);
                assert_eq!(hx_left.cmp(&hx_right), old_left.cmp(&old_right));
            }
        }
    }

    #[cfg(feature = "json")]
    #[test]
    fn serde_round_trips_text_and_null() {
        assert_eq!(
            serde_json::to_string(&HxString::from("q\"t")).unwrap(),
            "\"q\\\"t\""
        );
        assert_eq!(serde_json::to_string(&HxString::null()).unwrap(), "null");
        let back: HxString = serde_json::from_str("\"x\"").unwrap();
        assert_eq!(back.as_str(), "x");
        let null: HxString = serde_json::from_str("null").unwrap();
        assert!(null.is_null());
    }

    #[test]
    fn split_and_join_keep_haxe_results() {
        let fields = split_hx("a,,bé,", ",");
        let texts: Vec<String> = fields.to_vec().iter().map(|f| f.to_haxe_string()).collect();
        assert_eq!(texts, ["a", "", "bé", ""]);
        let chars = split_hx("aé😀", "");
        let texts: Vec<String> = chars.to_vec().iter().map(|f| f.to_haxe_string()).collect();
        assert_eq!(texts, ["a", "é", "😀"]);
        assert_eq!(fields.join(";"), "a;;bé;");

        let with_null = crate::array::Array::from_vec(vec![
            HxString::from("x"),
            HxString::null(),
            HxString::from("y"),
        ]);
        assert_eq!(with_null.join(", "), "x, null, y");
        assert_eq!(with_null.toString(), "[x,null,y]");
        assert_eq!(crate::array::Array::from_vec(vec![1, -2]).join("|"), "1|-2");
        assert_eq!(crate::array::Array::<HxString>::new().join(","), "");
    }

    #[test]
    fn last_index_of_matches_haxe_start_index_edges() {
        let s = "alpha/beta/alpha";

        assert_eq!(last_index_of(s, "alpha", None), 11);
        assert_eq!(last_index_of(s, "alpha", Some(7)), 0);
        assert_eq!(last_index_of(s, "/", None), 10);
        assert_eq!(last_index_of(s, "missing", None), -1);
        assert_eq!(last_index_of(s, "alpha", Some(-1)), -1);
        assert_eq!(last_index_of(s, "alpha", Some(999)), 11);
        assert_eq!(last_index_of(s, "", None), 16);
        assert_eq!(last_index_of(s, "", Some(-1)), 0);
        assert_eq!(last_index_of(s, "", Some(3)), 3);
        assert_eq!(last_index_of(s, "", Some(999)), 16);
    }
    /// Cases from Haxe's cross-target `TestStd.hx` parseFloat block, which every target must pass
    /// (the interpreter is excused only for `"6e"`), plus edge cases checked against `haxe --interp`.
    #[test]
    fn parse_float_reads_the_longest_decimal_prefix() {
        let same = |text: &str, expected: f64| {
            let actual = parse_float(text);
            assert!(
                actual == expected && actual.is_sign_negative() == expected.is_sign_negative(),
                "parse_float({text:?}) = {actual}, expected {expected}"
            );
        };
        same("0", 0.0);
        same("0.0", 0.0);
        same("0001", 1.0);
        same("0010", 10.0);
        same("100x123", 100.0);
        same("12foo13", 12.0);
        same("5.3 ", 5.3);
        same("5.3 1", 5.3);
        same("123.45", 123.45);
        same("+123.45", 123.45);
        same("-123.45", -123.45);
        same("   5.2", 5.2);
        same(" \t\n\x0b\x0c\r1.6", 1.6);
        same("  \t-1.6", -1.6);
        same("  \t+1.6", 1.6);
        same("2.426670815e12", 2.426670815e12);
        same("2.426670815E+12", 2.426670815e12);
        same("2.426670815e-12", 2.426670815e-12);
        same("6e", 6.0);
        same("6E", 6.0);
        same("1e+", 1.0);
        same("1e-x", 1.0);
        same("1.2.3", 1.2);
        same("2e0.5", 2.0);
        same("12 x", 12.0);
        same("  3.5e2abc", 350.0);
        same("-.5", -0.5);
        same("+1.", 1.0);
        same("1.e2", 100.0);
        same("-0", -0.0);
        same("-0x10", -0.0);
        same("0x1A", 0.0);
        same("1_000", 1.0);
        same("1,5", 1.0);
        same("7f", 7.0);
        same("1e400", f64::INFINITY);
        same("-1e400", f64::NEG_INFINITY);
        same("1e-400", 0.0);
        same("9007199254740993", 9007199254740992.0);
        same("4.9e-324", 4.9e-324);

        for text in [
            "",
            "   ",
            ".",
            "-",
            "+",
            ".e1",
            "e5",
            "abcd",
            "a10",
            "++12.3",
            "+-12.3",
            "-+12.3",
            "--12.3",
            "+ 12.3",
            "- 12.3",
            "Infinity",
            "-Infinity",
            "inf",
            "NaN",
            "nan",
            "\u{a0}12",
            "\u{3000}12",
            "\u{661}\u{662}",
        ] {
            assert!(
                parse_float(text).is_nan(),
                "parse_float({text:?}) should be NaN"
            );
        }
    }

    #[test]
    fn parse_skips_only_haxe_whitespace_and_reads_null_as_haxe_does() {
        assert_eq!(parse_int(" \t\n\x0b\x0c\r16"), Some(16));
        assert_eq!(parse_int(" \t\n\x0b\x0c\r0xa"), Some(10));
        assert_eq!(parse_int("\u{a0}12"), None);
        assert_eq!(parse_int("\u{2003}12"), None);
        assert_eq!(parse_int_nullable(None), None);
        assert_eq!(parse_int_nullable(Some("42")), Some(42));
        assert!(parse_float_nullable(None).is_nan());
        assert_eq!(parse_float_nullable(Some("4.5kg")), 4.5);
    }
}
