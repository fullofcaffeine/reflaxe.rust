package rust;

/**
 * rust.Vec<T>
 *
 * Rust-facing Vec type intended for the `metal` profile.
 *
 * Notes:
 * - This is an extern binding to Rust's `Vec<T>` (prelude type).
 * - Helper operations that need casts (usize/i32) live in `VecTools`.
 * - `VecTools` crosses into native Rust through a typed extern boundary (`std/rust/native/vec_tools.rs`),
 *   so app code stays free of raw injection.
 */
@:native("Vec")
extern class Vec<T> {
	public function new();

	/**
	 * Creates a native Rust vector from typed values.
	 *
	 * Why
	 * - Repeated `new Vec<T>()` and `push(...)` calls are noisy when all values are known at one call
	 *   site, and Rust warns about that shape through Clippy.
	 *
	 * What
	 * - Accepts one Haxe array literal whose values have one inferred type and returns `Vec<T>`.
	 * - Each value is evaluated exactly once from left to right.
	 *
	 * How
	 * - Write `Vec.of([first, second])`; the Rust backend lowers the exact typed array literal to
	 *   `vec![first, second]` in its structural Rust AST.
	 * - A stored Haxe `Array<T>` is not accepted because converting its shared Haxe representation is a
	 *   different operation owned by `VecTools.fromArray`.
	 * - Other targets still reject this Rust-only extern surface instead of receiving a hidden runtime
	 *   implementation.
	 */
	public static function of<T>(values:Array<T>):Vec<T>;

	@:rustMutating
	public function push(value:T):Void;

	@:rustMutating
	public function pop():Option<T>;

	/** Returns `true` when this native Rust vector has no elements. */
	@:native("is_empty")
	public function isEmpty():Bool;

	public function clone():Vec<T>;

	/**
	 * `iterator()` exists to make `for (x in vec)` typecheck in Haxe.
	 *
	 * The compiler special-cases `iterator()` on `rust.Vec<T>` and lowers it to
	 * `vec.iter().cloned()` in Rust output (to avoid moving the vec).
	 */
	@:native("iter")
	public function iterator():Iterator<T>;
}
