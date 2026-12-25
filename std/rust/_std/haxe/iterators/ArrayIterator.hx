package haxe.iterators;

/**
	The iterator that `array.iterator()` returns.

	Why
	- Haxe's own class has `inline` methods. When a function returns the iterator, as in
	  `function iterator() return items.iterator()`, Haxe copies their code into each loop, and that code reads
	  the private fields `current` and `array`. The Rust value has no such fields: it is `hxrt::iter::Iter<T>`.

	What
	- The same public class without inlining. A loop keeps its `hasNext()` and `next()` calls, which the
	  compiler turns into a Rust `for` loop.

	How
	- The class is `extern`, because the compiler maps the type and its constructor to `hxrt::iter::Iter<T>`.
	  Macros run inside Haxe itself and need the real code.
**/
#if macro
class ArrayIterator<T> {
	final array:Array<T>;
	var current:Int = 0;

	public inline function new(array:Array<T>) {
		this.array = array;
	}

	public inline function hasNext() {
		return current < array.length;
	}

	public inline function next() {
		return array[current++];
	}
}
#else
extern class ArrayIterator<T> {
	function new(array:Array<T>);
	function hasNext():Bool;
	function next():T;
}
#end
