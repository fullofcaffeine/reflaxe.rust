package haxe.iterators;

import haxe.Constraints.IMap;

/**
	MapKeyValueIterator (Rust target override)

	Why
	- The upstream Haxe stdlib provides `haxe.iterators.MapKeyValueIterator` as a generic helper that
	  builds `{key, value}` pairs by iterating `map.keys()` and calling `map.get(key)`.
	- Portable code and upstream std helpers may instantiate this class directly instead of only using
	  `for (kv in map.keyValueIterator())`.
	- The earlier Rust override was only a stub. That made Tier1 parity misleading because code could
	  typecheck while the actual helper returned no entries at runtime.

	What
	- Implements the upstream helper shape against the existing `haxe.Constraints.IMap` surface.
	- Supports the normal manual iterator protocol:
	  - `hasNext()`
	  - `next()`

	How
	- Stores the source map and an iterator over its keys.
	- `next()` pulls the next key and looks up the corresponding value through `map.get(key)`.
	- The loop body can remove an entry before the loop reaches it. Its value is then null. A value type
	  without null, as `Int`, gives the "Null Access" error that a missing `map.get(key)` also gives there.
**/
@:rustInferBounds
class MapKeyValueIterator<K, V> {
	final map:IMap<K, V>;
	final keys:Iterator<K>;

	public inline function new(map:IMap<K, V>) {
		this.keys = map.keys();
		this.map = map;
	}

	public inline function hasNext():Bool {
		return keys.hasNext();
	}

	public inline function next():{key:K, value:V} {
		var key = keys.next();
		var value:V = map.get(key);
		return {key: key, value: value};
	}
}
