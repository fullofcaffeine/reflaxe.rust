package haxe.ds;

/**
	A map from enum values to other values, sorted by key: first by constructor, then by arguments.

	Why
	- Haxe's own class is a tree that compares keys through its generic `compare(k1:K, k2:K)`, and passes
	  enum arguments, which are often of another type than `K`, to the same method. Rust has no such call.

	What
	- The same order, equality and iteration as Haxe's class. Values that Haxe cannot order, such as objects
	  in an enum argument, are equal only to themselves.

	How
	- Two arrays, sorted by key, with a binary search. Maps with enum keys are small, and a lookup then reads
	  contiguous memory. Enum arguments are compared as `Dynamic` values.
**/
@:rustInferBounds
class EnumValueMap<K:EnumValue, V> implements haxe.Constraints.IMap<K, V> {
	final sortedKeys:Array<K> = [];
	final sortedValues:Array<V> = [];

	public function new() {}

	public function set(key:K, value:V):Void {
		var at = find(key);
		if (at >= 0) {
			sortedValues[at] = value;
		} else {
			sortedKeys.insert(-at - 1, key);
			sortedValues.insert(-at - 1, value);
		}
	}

	public function get(key:K):Null<V> {
		var at = find(key);
		return at < 0 ? null : sortedValues[at];
	}

	public function exists(key:K):Bool
		return find(key) >= 0;

	public function remove(key:K):Bool {
		var at = find(key);
		if (at < 0)
			return false;
		sortedKeys.splice(at, 1);
		sortedValues.splice(at, 1);
		return true;
	}

	public function keys():Iterator<K>
		return sortedKeys.copy().iterator();

	public function iterator():Iterator<V>
		return sortedValues.copy().iterator();

	public function keyValueIterator():KeyValueIterator<K, V>
		return new haxe.iterators.MapKeyValueIterator(this);

	public function copy():EnumValueMap<K, V> {
		var copied = new EnumValueMap<K, V>();
		for (i in 0...sortedKeys.length) {
			copied.sortedKeys.push(sortedKeys[i]);
			copied.sortedValues.push(sortedValues[i]);
		}
		return copied;
	}

	public function toString():String {
		var text = "[";
		for (i in 0...sortedKeys.length)
			text += (i > 0 ? ", " : "") + Std.string(sortedKeys[i]) + " => " + Std.string(sortedValues[i]);
		return text + "]";
	}

	public function clear():Void {
		sortedKeys.resize(0);
		sortedValues.resize(0);
	}

	/** The position of `key`, or `-position - 1` of where it belongs when it is absent. **/
	function find(key:K):Int {
		var wanted:Dynamic = key; // dynamic-usage-guard: allow enum arguments have any type
		var low = 0;
		var high = sortedKeys.length - 1;
		while (low <= high) {
			var middle = (low + high) >> 1;
			var candidate:Dynamic = sortedKeys[middle]; // dynamic-usage-guard: allow enum arguments have any type
			var order = EnumKeys.compare(candidate, wanted);
			if (order == 0)
				return middle;
			if (order < 0)
				low = middle + 1;
			else
				high = middle - 1;
		}
		return -low - 1;
	}
}

/** The order of two enum values that the runtime alone can compare: their arguments have any type. **/
@:native("hxrt::dynamic")
private extern class EnumKeys {
	@:native("compare_enum_keys") static function compare(a:rust.Ref<Dynamic>, b:rust.Ref<Dynamic>):Int; // dynamic-usage-guard: allow enum arguments have any type
}
