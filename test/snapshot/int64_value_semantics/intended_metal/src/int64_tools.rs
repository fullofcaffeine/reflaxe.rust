//! Native operations behind `haxe.Int64` (haxe_rust-88cu).
//!
//! Why: `haxe.Int64` lowers to a plain Rust `i64`; these functions give its operators Haxe's integer
//! rules, which differ from Rust's defaults.
//!
//! What: arithmetic wraps on overflow (`wrapping_*`), shift counts use their low 6 bits, `>>>` shifts
//! in zero bits through `u64`, and `compare`/`ucompare` return a negative, zero, or positive `i32`.
//! Division by zero is checked by the Haxe caller, which throws a Haxe exception.
//!
//! How: `std/rust/_std/haxe/Int64.hx` binds these through the extern `Int64Native` and
//! `@:rustExtraSrc`, so this file is emitted only when a program uses Int64 operators.

pub struct Int64Tools;

impl Int64Tools {
    #[inline(always)]
    pub fn make(high: i32, low: i32) -> i64 {
        ((high as i64) << 32) | ((low as u32) as i64)
    }
    #[inline(always)]
    pub fn of_int(x: i32) -> i64 {
        x as i64
    }
    /// Caller passes a whole number within +/-(2^53 - 1), so the conversion is exact.
    #[inline(always)]
    pub fn of_float(x: f64) -> i64 {
        x as i64
    }
    #[inline(always)]
    pub fn high(a: i64) -> i32 {
        (a >> 32) as i32
    }
    #[inline(always)]
    pub fn low(a: i64) -> i32 {
        a as i32
    }
    #[inline(always)]
    pub fn add(a: i64, b: i64) -> i64 {
        a.wrapping_add(b)
    }
    #[inline(always)]
    pub fn sub(a: i64, b: i64) -> i64 {
        a.wrapping_sub(b)
    }
    #[inline(always)]
    pub fn mul(a: i64, b: i64) -> i64 {
        a.wrapping_mul(b)
    }
    /// Caller checks `b != 0`. `MIN / -1` wraps to `MIN`.
    #[inline(always)]
    pub fn div(a: i64, b: i64) -> i64 {
        a.wrapping_div(b)
    }
    /// Caller checks `b != 0`. `MIN % -1` is `0`.
    #[inline(always)]
    pub fn rem(a: i64, b: i64) -> i64 {
        a.wrapping_rem(b)
    }
    #[inline(always)]
    pub fn neg(a: i64) -> i64 {
        a.wrapping_neg()
    }
    #[inline(always)]
    pub fn not(a: i64) -> i64 {
        !a
    }
    #[inline(always)]
    pub fn and(a: i64, b: i64) -> i64 {
        a & b
    }
    #[inline(always)]
    pub fn or(a: i64, b: i64) -> i64 {
        a | b
    }
    #[inline(always)]
    pub fn xor(a: i64, b: i64) -> i64 {
        a ^ b
    }
    /// Shift counts use the low six bits, as Haxe's `b &= 63`.
    #[inline(always)]
    pub fn shl(a: i64, b: i32) -> i64 {
        a.wrapping_shl(b as u32)
    }
    #[inline(always)]
    pub fn shr(a: i64, b: i32) -> i64 {
        a.wrapping_shr(b as u32)
    }
    #[inline(always)]
    pub fn ushr(a: i64, b: i32) -> i64 {
        ((a as u64).wrapping_shr(b as u32)) as i64
    }
    #[inline(always)]
    pub fn compare(a: i64, b: i64) -> i32 {
        (a > b) as i32 - (a < b) as i32
    }
    #[inline(always)]
    pub fn ucompare(a: i64, b: i64) -> i32 {
        ((a as u64) > (b as u64)) as i32 - ((a as u64) < (b as u64)) as i32
    }
    #[inline(always)]
    pub fn eq(a: i64, b: i64) -> bool {
        a == b
    }
    #[inline(always)]
    pub fn is_neg(a: i64) -> bool {
        a < 0
    }
}
