/// Nullable Haxe `String` representation.
///
/// Why
/// - In Haxe, `String` is a reference type and can be `null` by default.
/// - Rust's `String` is an owned value and cannot represent `null` without a wrapper.
///
/// What
/// - Wraps `Option<String>`.
/// - `Default` is `null`, so uninitialized locals/fields match Haxe semantics.
///
/// How
/// - `as_str()` throws a catchable Haxe exception on null dereference ("Null Access").
/// - `to_haxe_string()` matches `Std.string` behavior: null becomes `"null"`.
#[derive(Clone, Debug, Default, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct HxString(Option<String>);

impl HxString {
    #[inline]
    pub fn new(s: String) -> Self {
        Self(Some(s))
    }

    #[inline]
    pub fn null() -> Self {
        Self(None)
    }

    #[inline]
    pub fn is_null(&self) -> bool {
        self.0.is_none()
    }

    #[inline]
    pub fn is_some(&self) -> bool {
        self.0.is_some()
    }

    #[inline]
    pub fn as_deref(&self) -> Option<&str> {
        self.0.as_deref()
    }

    #[inline]
    pub fn as_str(&self) -> &str {
        match &self.0 {
            Some(s) => s.as_str(),
            None => crate::exception::throw(crate::dynamic::from(String::from("Null Access"))),
        }
    }

    #[inline]
    pub fn to_haxe_string(&self) -> String {
        match &self.0 {
            Some(s) => s.clone(),
            None => String::from("null"),
        }
    }
}

impl From<&str> for HxString {
    #[inline]
    fn from(value: &str) -> Self {
        Self::new(String::from(value))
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
        Self(value)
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
    fn fmt(&self, f: &mut std::fmt::Formatter<'_>) -> std::fmt::Result {
        write!(f, "{}", self.to_haxe_string())
    }
}

impl serde::Serialize for HxString {
    fn serialize<S>(&self, serializer: S) -> Result<S::Ok, S::Error>
    where
        S: serde::Serializer,
    {
        serde::Serialize::serialize(&self.0, serializer)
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

pub fn parse_float(s: &str) -> f64 {
    s.parse::<f64>().unwrap_or(f64::NAN)
}

/// Haxe `Std.parseInt`.
///
/// Why
/// - Rust's `str::parse::<i32>()` requires the whole string to be an integer.
/// - Haxe parses a leading integer prefix, accepts leading whitespace/signs, supports `0x`/`0X`,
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
    let s = s.trim_start();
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
pub fn len(s: &str) -> i32 {
    s.chars().count() as i32
}

fn byte_index_at_char(s: &str, char_index: i32) -> usize {
    let idx = char_index.max(0) as usize;
    if idx == 0 {
        return 0;
    }
    s.char_indices()
        .nth(idx)
        .map(|(byte_i, _)| byte_i)
        .unwrap_or(s.len())
}

#[inline]
pub fn char_at(s: &str, index: i32) -> String {
    if index < 0 {
        return String::new();
    }
    s.chars()
        .nth(index as usize)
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
pub fn char_code_at(s: &str, index: i32) -> Option<i32> {
    if index < 0 {
        return None;
    }
    s.chars().nth(index as usize).map(|c| c as u32 as i32)
}

/// Haxe-like `substr(pos, ?len)` on Unicode scalar indices.
pub fn substr(s: &str, pos: i32, length: Option<i32>) -> String {
    let total = len(s);
    let mut start = pos;
    if start < 0 {
        start += total;
    }
    if start < 0 {
        start = 0;
    }
    if start > total {
        start = total;
    }

    let mut end = match length {
        None => total,
        Some(l) => {
            if l <= 0 {
                start
            } else {
                (start + l).min(total)
            }
        }
    };
    if end < start {
        end = start;
    }

    let start_b = byte_index_at_char(s, start);
    let end_b = byte_index_at_char(s, end);
    s.get(start_b..end_b).unwrap_or("").to_string()
}

/// Haxe-like `substring(start, ?end)` on Unicode scalar indices: negative positions become 0, both are
/// clamped to the length, and they are swapped when `start > end`.
pub fn substring(s: &str, start: i32, end: Option<i32>) -> String {
    let total = len(s);
    let mut from = start.max(0).min(total);
    let mut to = end.unwrap_or(total).max(0).min(total);
    if from > to {
        std::mem::swap(&mut from, &mut to);
    }
    substr(s, from, Some(to - from))
}

#[inline]
pub fn to_lower_case(s: &str) -> String {
    s.to_lowercase()
}

pub fn index_of(s: &str, sub: &str, from_index: Option<i32>) -> i32 {
    let total = len(s);
    let mut from = from_index.unwrap_or(0);
    if from < 0 {
        from = 0;
    }
    if from > total {
        return -1;
    }
    let start_b = byte_index_at_char(s, from);
    let hay = &s[start_b..];
    let Some(off_b) = hay.find(sub) else {
        return -1;
    };

    // Convert byte offset to char index.
    let upto = &s[..start_b + off_b];
    len(upto)
}

pub fn last_index_of(s: &str, sub: &str, start_index: Option<i32>) -> i32 {
    let total = len(s);

    if sub.is_empty() {
        return start_index.unwrap_or(total).clamp(0, total);
    }

    let mut start = start_index.unwrap_or(total);
    if start < 0 {
        return -1;
    }
    if start > total {
        start = total;
    }

    let needle_len = len(sub);
    let end = (start + needle_len).min(total);
    let end_b = byte_index_at_char(s, end);
    let hay = &s[..end_b];
    let Some(off_b) = hay.rfind(sub) else {
        return -1;
    };

    len(&s[..off_b])
}

pub fn split(s: &str, delim: &str) -> crate::array::Array<String> {
    if delim.is_empty() {
        return crate::array::Array::from_vec(s.chars().map(|c| c.to_string()).collect());
    }
    crate::array::Array::from_vec(s.split(delim).map(|x| x.to_string()).collect())
}

pub fn split_hx(s: &str, delim: &str) -> crate::array::Array<HxString> {
    if delim.is_empty() {
        return crate::array::Array::from_vec(
            s.chars().map(|c| HxString::from(c.to_string())).collect(),
        );
    }
    crate::array::Array::from_vec(
        s.split(delim)
            .map(|x| HxString::from(x.to_string()))
            .collect(),
    )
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
///   this boundary accepts any `AsRef<str>` so both compile without callsite hacks.
#[inline]
pub fn fast_code_at_or_eof<S: AsRef<str>>(s: S, index: i32) -> i32 {
    char_code_at(s.as_ref(), index).unwrap_or(-1)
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
    use super::last_index_of;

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
}
