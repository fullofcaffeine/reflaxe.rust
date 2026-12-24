package haxe.io;

/**
	`haxe.io.BytesData` (Rust target override)

	Why
	- Libraries read bytes through `bytes.getData()` when they want the target's own storage. Upstream's
	  fallback for an unknown target is `Array<Int>`, which would copy every byte and then lose writes.

	What
	- A view of the same Rust buffer as its `Bytes`: `length`, and reading and writing by index. A write
	  through the view is visible in the `Bytes`, as on the other sys targets.

	How
	- An abstract over `Bytes`, so it adds no Rust type, allocation or call.
**/
abstract BytesData(Bytes) {
	/** The number of bytes. **/
	public var length(get, never):Int;

	@:allow(haxe.io.Bytes)
	inline function new(bytes:Bytes)
		this = bytes;

	@:allow(haxe.io.Bytes)
	inline function owner():Bytes
		return this;

	inline function get_length():Int
		return this.length;

	@:arrayAccess inline function get(index:Int):Int
		return this.get(index);

	@:arrayAccess inline function set(index:Int, value:Int):Int {
		this.set(index, value);
		return value;
	}
}
