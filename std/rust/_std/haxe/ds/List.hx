package haxe.ds;

/**
	`haxe.ds.List<T>` (reflaxe.rust)

	Why:
	- Haxe programs use `List` as a queue (`add` and `pop`) or as a stack (`push` and `pop`), so both ends
	  must be fast. Haxe's own implementation is a chain of nodes. In Rust, freeing a long chain of
	  references recurses once for each node and can overflow the stack.

	What:
	- Haxe's complete `List` API with the same results.

	How:
	- Two arrays hold the elements: `front`, in reverse order, takes `push`, and `back` takes `add`. The
	  list is `front` from its end to its start, followed by `back` from index `start`.
	- `pop` takes from the end of `front`, or moves `start` forward. The slots before `start` are removed
	  when they are at least half of `back`, so a queue moves each element at most a few times.
	- An iterator goes over the elements that the list had when the loop began. Removing elements inside
	  the loop is safe. An element added inside the loop is not visited, which Haxe's own version does.
	- `@:rustInferBounds` lets the compiler find what `T` must be able to do. Only a program that calls
	  `remove` needs elements that can be compared.
**/
@:rustInferBounds
class List<T> {
	public var length(default, null):Int;

	var front:Array<T>;
	var back:Array<T>;
	var start:Int;

	public function new() {
		front = [];
		back = [];
		start = 0;
		length = 0;
	}

	public function add(item:T):Void {
		back.push(item);
		length = length + 1;
	}

	public function push(item:T):Void {
		front.push(item);
		length = length + 1;
	}

	public function first():Null<T> {
		if (length == 0)
			return null;
		return front.length > 0 ? front[front.length - 1] : back[start];
	}

	public function last():Null<T> {
		if (length == 0)
			return null;
		return back.length > start ? back[back.length - 1] : front[0];
	}

	public function pop():Null<T> {
		if (length == 0)
			return null;
		length = length - 1;
		if (front.length > 0)
			return front.pop();
		var item = back[start];
		start = start + 1;
		if (start * 2 >= back.length) {
			back.splice(0, start);
			start = 0;
		}
		return item;
	}

	public function isEmpty():Bool
		return length == 0;

	public function clear():Void {
		front = [];
		back = [];
		start = 0;
		length = 0;
	}

	public function remove(v:T):Bool {
		var index = front.length - 1;
		while (index >= 0) {
			if (front[index] == v) {
				front.splice(index, 1);
				length = length - 1;
				return true;
			}
			index = index - 1;
		}
		index = start;
		while (index < back.length) {
			if (back[index] == v) {
				back.splice(index, 1);
				length = length - 1;
				return true;
			}
			index = index + 1;
		}
		return false;
	}

	public function iterator():Iterator<T> {
		#if macro
		return [].iterator();
		#else
		return ListNative.iterator(elements());
		#end
	}

	public function keyValueIterator():KeyValueIterator<Int, T>
		return elements().keyValueIterator();

	public function toString():String
		return "{" + elements().join(", ") + "}";

	public function join(sep:String):String
		return elements().join(sep);

	public function filter(f:T->Bool):List<T> {
		var kept = new List<T>();
		for (item in elements())
			if (f(item))
				kept.add(item);
		return kept;
	}

	public function map<X>(f:T->X):List<X> {
		var mapped = new List<X>();
		for (item in elements())
			mapped.add(f(item));
		return mapped;
	}

	/** The elements in order, in a new array. **/
	function elements():Array<T> {
		var all = front.copy();
		all.reverse();
		return all.concat(start == 0 ? back : back.slice(start));
	}
}

/**
	`haxe.ds.ListNative`

	Why:
	- `List<T>` is backed by `Array<T>` on this target, but the old iterator implementation used
	  inline raw Rust to build `hxrt::iter::Iter<T>`.
	- Strict metal treats that raw expression as an ERaw fallback, which makes any std surface that
	  mentions `List` fail metal-clean checks.

	What:
	- Tiny typed extern facade for constructing the Haxe iterator runtime shape from the backing
	  array.

	How:
	- Bound to `std/haxe/ds/native/list_native.rs` through `@:rustExtraSrc`.
	- The Rust helper clones the array into a Vec and returns `hxrt::iter::Iter<T>`, matching the
	  structural `Iterator<T>` representation used by haxe.rust.
**/
@:native("crate::list_native::ListNative")
@:rustExtraSrc("haxe/ds/native/list_native.rs")
private extern class ListNative {
	@:rustGeneric("T: Clone")
	public static function iterator<T>(items:Array<T>):Iterator<T>;
}
