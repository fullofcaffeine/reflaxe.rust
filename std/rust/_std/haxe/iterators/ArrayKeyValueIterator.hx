package haxe.iterators;

/**
	The iterator that `array.keyValueIterator()` returns: Haxe's class without inlining.

	See `ArrayIterator` for the reason. Its Rust value is an `hxrt::iter::Iter` of key and value records.
**/
#if macro
class ArrayKeyValueIterator<T> {
	var current:Int = 0;
	var array:Array<T>;

	public inline function new(array:Array<T>) {
		this.array = array;
	}

	public inline function hasNext():Bool {
		return current < array.length;
	}

	public inline function next():{key:Int, value:T} {
		return {value: array[current], key: current++};
	}
}
#else
extern class ArrayKeyValueIterator<T> {
	function new(array:Array<T>);
	function hasNext():Bool;
	function next():{key:Int, value:T};
}
#end
