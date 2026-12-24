package haxe.ds;

import haxe.Constraints.IMap;
import rust.HashMap;
import rust.HashMapTools;
import rust.OptionTools;

/**
	IntMap (Rust target)

	Why
	- `haxe.ds.IntMap` is a common specialization behind `Map<Int, V>`.
	- Rust's `HashMap<i32, V>` is a good backend representation for Haxe `Int` keys.

	What
	- Implements the standard Haxe `IntMap<T>` API on the Rust target.
	- Backed by Rust `std::collections::HashMap<i32, T>` under the portable class-instance model.

	How
	- `get()` returns `Null<T>` in Haxe; this is lowered to `Option<T>` in Rust output.
	- Value-returning operations clone (`T: Clone`).
	- Iterators are returned as owned Rust iterators (`Vec<_>.into_iter()`), intended for `for` loops.
**/
@:rustInferBounds
class IntMap<T> implements IMap<Int, T> {
	/** The entries. **/
	final h:HashMap<Int, T>;

	public function new():Void
		h = new HashMap();

	public function set(key:Int, value:T):Void
		h.insert(key, value);

	@:rustReturn("Option<T>")
	public function get(key:Int):Null<T>
		return HashMapTools.getCloned(h, key);

	public function exists(key:Int):Bool
		return h.containsKey(key);

	public function remove(key:Int):Bool
		return OptionTools.isSome(h.remove(key));

	public function keys():Iterator<Int>
		return HashMapTools.keysOwned(h);

	public function iterator():Iterator<T>
		return HashMapTools.valuesOwned(h);

	public function keyValueIterator():KeyValueIterator<Int, T>
		return HashMapTools.keyValuesOwned(h);

	public function copy():IntMap<T> {
		var copied = new IntMap<T>();
		for (key => value in this)
			copied.set(key, value);
		return copied;
	}

	/** Haxe's text of a map: `[key => value, ...]`. **/
	public function toString():String {
		var text = "[";
		var separator = "";
		for (key in HashMapTools.keysOwned(h)) {
			text += separator + key + " => " + Std.string(get(key));
			separator = ", ";
		}
		return text + "]";
	}

	public function clear():Void
		h.clear();
}
