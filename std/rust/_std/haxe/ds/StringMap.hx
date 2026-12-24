package haxe.ds;

import haxe.Constraints.IMap;
import rust.HashMap;
import rust.HashMapTools;
import rust.OptionTools;

/**
	StringMap (Rust target)

	Why
	- A large amount of portable Haxe code relies on `haxe.ds.StringMap` (directly, or via `Map<String, V>`).
	- Rust has no built-in "null", so *absence* is represented in Rust output via `Option<T>` (backend detail).
	- We want a fast, predictable implementation backed by Rust's standard `HashMap`.

	What
	- Implements the standard Haxe `StringMap<T>` API on the Rust target.
	- Backed by Rust `std::collections::HashMap<String, T>` and generated as a normal Haxe class,
	  which means instances use the same `HxRef` runtime reference model as other portable classes.

	How
	- `get()` returns `Null<T>` per Haxe API. In Rust output this is lowered to `Option<T>`:
	  - `Some(v)` when present
	  - `None` when missing
	- For simplicity and to preserve Haxe "values can be re-used" expectations, `get()/iterator()/keyValueIterator()`
	  clone stored values (`T: Clone` in Rust output).
	- Iteration methods (`keys()`, `iterator()`, `keyValueIterator()`) return owned Rust iterators
	  (`Vec<_>.into_iter()`), and the compiler lowers Haxe `for` loops to Rust `for` loops over these iterators.
	  Manual `.hasNext()` / `.next()` usage is not guaranteed to work yet.
**/
@:rustInferBounds
class StringMap<T> implements IMap<String, T> {
	/** The entries. **/
	final h:HashMap<String, T>;

	public function new():Void
		h = new HashMap();

	public function set(key:String, value:T):Void
		h.insert(key, value);

	@:rustReturn("Option<T>")
	public function get(key:String):Null<T>
		return HashMapTools.getCloned(h, key);

	public function exists(key:String):Bool
		return h.containsKey(key);

	public function remove(key:String):Bool
		return OptionTools.isSome(h.remove(key));

	public function keys():Iterator<String>
		return HashMapTools.keysOwned(h);

	public function iterator():Iterator<T>
		return HashMapTools.valuesOwned(h);

	public function keyValueIterator():KeyValueIterator<String, T>
		return HashMapTools.keyValuesOwned(h);

	public function copy():StringMap<T> {
		var copied = new StringMap<T>();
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
