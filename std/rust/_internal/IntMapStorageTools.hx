package rust._internal;

/**
 * `rust._internal.IntMapStorageTools`
 *
 * Why
 * - `haxe.ds.IntMap` needs typed access to its Rust storage, and the operations need Rust trait
 *   bounds and ownership the Haxe surface cannot spell, so they live in a hand-written Rust helper.
 * - Each map kind owns its own helper module. The helper is copied into the generated crate only
 *   when this class survives dead-code elimination, so an unused map kind adds no Rust code and
 *   the helper never references map types that were removed.
 *
 * What
 * - A typed extern surface over `rust/native/int_map_storage*.rs`; callers stay strongly typed.
 *
 * How
 * - `@:native` binds this type to the generated helper module from `@:rustExtraSrc`.
 * - `@:rustGeneric(...)` preserves Rust trait constraints at the API boundary.
 */
@:native("crate::int_map_storage::IntMapStorageTools")
@:rustExtraSrc("rust/native/int_map_storage.rs")
extern class IntMapStorageTools {
	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function intMapSet<V>(map:haxe.ds.IntMap<V>, key:Int, value:V):Void;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	@:rustReturn("Option<V>")
	public static function intMapGetCloned<V>(map:haxe.ds.IntMap<V>, key:Int):Null<V>;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function intMapExists<V>(map:haxe.ds.IntMap<V>, key:Int):Bool;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function intMapRemoveExists<V>(map:haxe.ds.IntMap<V>, key:Int):Bool;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function intMapKeysOwned<V>(map:haxe.ds.IntMap<V>):Iterator<Int>;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function intMapValuesOwned<V>(map:haxe.ds.IntMap<V>):Iterator<V>;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function intMapKeyValuesOwned<V>(map:haxe.ds.IntMap<V>):KeyValueIterator<Int, V>;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function intMapCloneInto<V>(dst:haxe.ds.IntMap<V>, src:haxe.ds.IntMap<V>):Void;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function intMapDebugString<V>(map:haxe.ds.IntMap<V>):String;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function intMapClear<V>(map:haxe.ds.IntMap<V>):Void;
}
