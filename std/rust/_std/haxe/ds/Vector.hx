package haxe.ds;

private typedef VectorData<T> = Array<T>;

/**
	`haxe.ds.Vector<T>` (reflaxe.rust)

	Why:
	- For a target that it does not know, Haxe's own version makes a vector of empty slots and fills them one
	  by one, also in `fromArrayCopy`, `copy` and `map`. That is slow, and an empty slot has no value for a type
	  that is never null in Rust: `Vector.fromArrayCopy(brains)` with an interface `Brain` stopped with
	  "Null Access" in metal.

	What:
	- Haxe's complete `Vector` API with the same results.

	How:
	- The storage is an `Array<T>`, and a method that gives new storage copies or maps that array directly, as
	  Haxe does for JavaScript, Python and C++.
	- `copy` and `join` have no type parameter of their own. Haxe's version declares `copy<T>()`, whose `T` is not
	  the element type, so `var c = v.copy()` lost the element type of `v`.
**/
abstract Vector<T>(VectorData<T>) {
	/** A vector of `length` slots that hold `0`, `0.0`, `false` or `null`. **/
	extern overload public inline function new(length:Int) {
		this = [];
		untyped this.length = length;
	}

	/** A vector of `length` slots that hold `defaultValue`. **/
	extern overload public inline function new(length:Int, defaultValue:T):Vector<T> {
		this = [for (_ in 0...length) defaultValue];
	}

	@:op([]) public inline function get(index:Int):T
		return this[index];

	@:op([]) public inline function set(index:Int, val:T):T
		return this[index] = val;

	public var length(get, never):Int;

	inline function get_length():Int
		return this.length;

	/** Sets every slot to `value`. **/
	public inline function fill(value:T):Void
		for (i in 0...length)
			this[i] = value;

	/** Copies `len` elements from `src` to `dest`, which can be the same vector. **/
	public static function blit<T>(src:Vector<T>, srcPos:Int, dest:Vector<T>, destPos:Int, len:Int):Void {
		if (src == dest && srcPos < destPos) {
			var i = len;
			while (i > 0) {
				i--;
				dest[destPos + i] = src[srcPos + i];
			}
		} else {
			for (i in 0...len)
				dest[destPos + i] = src[srcPos + i];
		}
	}

	/** A new array with the elements of this vector. **/
	public inline function toArray():Array<T>
		return this.copy();

	/** The array that stores the elements, not a copy. **/
	public inline function toData():VectorData<T>
		return cast this;

	/** A vector that uses `data` as its storage. **/
	static public inline function fromData<T>(data:VectorData<T>):Vector<T>
		return cast data;

	/** A new vector with the elements of `array`. **/
	static public inline function fromArrayCopy<T>(array:Array<T>):Vector<T>
		return cast array.copy();

	/** A new vector with the same elements. **/
	public inline function copy():Vector<T>
		return cast this.copy();

	/** The elements as text, with `sep` between them. **/
	public inline function join(sep:String):String
		return this.join(sep);

	/** A new vector with the result of `f` for each element, in order. **/
	public inline function map<S>(f:T->S):Vector<S>
		return cast this.map(f);

	/** Sorts this vector in place. The order of equal elements is not specified. **/
	public inline function sort(f:T->T->Int):Void
		this.sort(f);
}
