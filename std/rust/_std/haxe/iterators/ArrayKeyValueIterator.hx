package haxe.iterators;

/**
	The iterator that `array.keyValueIterator()` returns: Haxe's class without inlining.

	See `ArrayIterator` for the reason. Its Rust value is an `hxrt::iter::Iter` of key and value records.
**/
#if !macro
extern
#end
class ArrayKeyValueIterator<T> {
	#if macro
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
	#else
	function new(array:Array<T>);
	function hasNext():Bool;
	function next():{key:Int, value:T};
	#end
}
