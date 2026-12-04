/**
	A program's own generic class named `Vec`, in the root package.

	Haxe prints the extern `rust.Vec` (`@:native("Vec")`) as `Vec` too, once it has applied native
	names. The compiler must still give each class its own Rust type.
**/
class Vec<T> {
	public var first:T;

	public function new(first:T) {
		this.first = first;
	}
}
