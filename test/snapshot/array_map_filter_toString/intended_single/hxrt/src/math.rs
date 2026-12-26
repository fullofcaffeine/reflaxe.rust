//! Random numbers for Haxe `Math.random` and `Std.random`, and the remainder of whole numbers.
//!
//! Why
//! - Rust's standard library has no random number generator, and these two Haxe APIs need only a
//!   uniform, non-cryptographic source (haxe_rust-hx8t, haxe_rust-ykmn).
//!
//! What
//! - `random()` returns a `Float` in `[0, 1)`; `random_int(max)` returns an `Int` in `[0, max)`, and 0 when
//!   `max <= 1`, as Haxe specifies.
//!
//! How
//! - One xorshift64* state per thread, seeded once from the clock and the state's address, so threads
//!   do not share or contend for a generator. It is not suitable for cryptography.

use std::cell::Cell;
use std::time::{SystemTime, UNIX_EPOCH};

thread_local! {
    static STATE: Cell<u64> = const { Cell::new(0) };
}

fn next_u64() -> u64 {
    STATE.with(|state| {
        let mut x = state.get();
        if x == 0 {
            let nanos = SystemTime::now()
                .duration_since(UNIX_EPOCH)
                .map(|d| d.as_nanos() as u64)
                .unwrap_or(0x9E37_79B9_7F4A_7C15);
            x = nanos ^ (state as *const Cell<u64> as u64).rotate_left(32) ^ 0x9E37_79B9_7F4A_7C15;
            if x == 0 {
                x = 0x9E37_79B9_7F4A_7C15;
            }
        }
        x ^= x >> 12;
        x ^= x << 25;
        x ^= x >> 27;
        state.set(x);
        x.wrapping_mul(0x2545_F491_4F6C_DD1D)
    })
}

/// Haxe `Math.random()`: a `Float` in `[0, 1)`.
pub fn random() -> f64 {
    (next_u64() >> 11) as f64 / (1u64 << 53) as f64
}

/// Haxe `Std.random(max)`: an `Int` in `[0, max)`, or 0 when `max <= 1`.
pub fn random_int(max: i32) -> i32 {
    if max <= 1 {
        return 0;
    }
    (next_u64() % max as u64) as i32
}

/// Haxe `left % right` for two `Int` values whose divisor is only known when the program runs.
///
/// Why: Rust's `%` stops the program for a divisor of zero. No `Int` can stand for the result, so Haxe code
/// gets an exception that it can catch, which needs the runtime. `i32::MIN % -1` is 0 in Haxe, and Rust's `%`
/// also stops there. The test for zero costs nothing extra: Rust makes the same one.
#[inline]
pub fn int_remainder(left: i32, right: i32) -> i32 {
    if right == 0 {
        division_by_zero()
    }
    left.wrapping_rem(right)
}

#[cold]
#[inline(never)]
fn division_by_zero() -> ! {
    crate::exception::throw(crate::dynamic::from(String::from("Division by zero")))
}

#[cfg(test)]
mod tests {
    use super::{int_remainder, random, random_int};

    #[test]
    fn remainder_of_whole_numbers() {
        assert_eq!(int_remainder(-7, 3), -1);
        assert_eq!(int_remainder(i32::MIN, -1), 0);
        let caught = crate::exception::catch_unwind(|| int_remainder(7, 0));
        assert_eq!(caught.unwrap_err().to_haxe_string(), "Division by zero");
    }

    #[test]
    fn values_stay_in_their_ranges() {
        for _ in 0..10_000 {
            let r = random();
            assert!((0.0..1.0).contains(&r));
            let i = random_int(7);
            assert!((0..7).contains(&i));
        }
        assert_eq!(random_int(1), 0);
        assert_eq!(random_int(0), 0);
        assert_eq!(random_int(-5), 0);
    }

    #[test]
    fn values_vary() {
        let first = random();
        assert!((0..100).any(|_| random() != first));
    }
}
