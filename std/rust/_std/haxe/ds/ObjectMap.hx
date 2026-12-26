package haxe.ds;

import haxe.Constraints.IMap;
import rust.HashMap;
import rust.HashMapTools;
import rust.OptionTools;
import rust.Ref;

/**
	ObjectMap (Rust target)

	Why
	- Haxe `ObjectMap<K, V>` is used when `K` is an object/structure key (behind `Map<K, V>` specialization).
	- Rust requires a hashable key; for portable Haxe object keys we need an identity-based strategy.

	What
	- A best-effort `ObjectMap<K, V>` implementation for the Rust target.
	- Intended for **class instance** keys (`K` being a portable Haxe class), which are represented as
	  `HxRef`/`HxDynRef` handles in Rust output and can be identity-keyed.

	How
	- The identity of a key is the address of the object that its runtime handle points to.
	- Two internal hash maps are kept:
	  - `keysMap`: id -> original key (so `keys()` can yield `K`)
	  - `valuesMap`: id -> value
	- Limitations (documented):
	  - Keys that are not portable Haxe class instances may not compile/work because the identity
		function expects the runtime handle identity interface.
	  - Value-returning operations clone (`K: Clone`, `V: Clone`) for Haxe-like reuse semantics.
**/
@:rustInferBounds
class ObjectMap<K:{}, V> implements IMap<K, V> {
	/** The keys by their identity. **/
	final keysById:HashMap<ObjectId, K>;

	/** The values by the identity of their key. **/
	final valuesById:HashMap<ObjectId, V>;

	public function new():Void {
		keysById = new HashMap();
		valuesById = new HashMap();
	}

	public function set(key:K, value:V):Void {
		var id = ObjectIdentity.of(key);
		keysById.insert(id, key);
		valuesById.insert(id, value);
	}

	@:rustReturn("Option<V>")
	public function get(key:K):Null<V> {
		var id = ObjectIdentity.of(key);
		return HashMapTools.getCloned(valuesById, id);
	}

	public function exists(key:K):Bool {
		var id = ObjectIdentity.of(key);
		return keysById.containsKey(id);
	}

	public function remove(key:K):Bool {
		var id = ObjectIdentity.of(key);
		valuesById.remove(id);
		return OptionTools.isSome(keysById.remove(id));
	}

	public function keys():Iterator<K>
		return HashMapTools.valuesOwned(keysById);

	public function iterator():Iterator<V>
		return HashMapTools.valuesOwned(valuesById);

	public function keyValueIterator():KeyValueIterator<K, V>
		return new haxe.iterators.MapKeyValueIterator(this);

	public function copy():ObjectMap<K, V> {
		var copied = new ObjectMap<K, V>();
		for (key => value in this)
			copied.set(key, value);
		return copied;
	}

	/** Haxe's text of a map: `[key => value, ...]`. **/
	public function toString():String {
		var text = "[";
		var separator = "";
		for (key => value in this) {
			text += separator + Std.string(key) + " => " + Std.string(value);
			separator = ", ";
		}
		return text + "]";
	}

	public function clear():Void {
		keysById.clear();
		valuesById.clear();
	}
}

/** The runtime's identity of an object, which no two live objects share. **/
@:native("hxrt::hxref")
private extern class ObjectIdentity {
	@:rustGeneric("K: hxrt::hxref::HxRefLike")
	@:native("ptr_id") static function of<K>(key:Ref<K>):ObjectId;
}

/** The address of an object, a Rust `usize`. Haxe code only passes it on. **/
@:native("usize")
private extern class ObjectId {}
