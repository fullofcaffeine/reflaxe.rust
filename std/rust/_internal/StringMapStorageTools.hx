package rust._internal;

/**
 * `rust._internal.StringMapStorageTools`
 *
 * Why
 * - `haxe.ds.StringMap` needs typed access to its Rust storage, and the operations need Rust trait
 *   bounds and ownership the Haxe surface cannot spell, so they live in a hand-written Rust helper.
 * - Each map kind owns its own helper module. The helper is copied into the generated crate only
 *   when this class survives dead-code elimination, so an unused map kind adds no Rust code and
 *   the helper never references map types that were removed.
 *
 * What
 * - A typed extern surface over `rust/native/string_map_storage*.rs`; callers stay strongly typed.
 *
 * How
 * - `@:native` binds this type to the generated helper module from `@:rustExtraSrc`.
 * - `@:rustGeneric(...)` preserves Rust trait constraints at the API boundary.
 */
#if rust_string_nullable
@:native("crate::string_map_storage_nullable::StringMapStorageTools")
@:rustExtraSrc("rust/native/string_map_storage_nullable.rs")
#else
@:native("crate::string_map_storage::StringMapStorageTools")
@:rustExtraSrc("rust/native/string_map_storage.rs")
#end
extern class StringMapStorageTools {
	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function stringMapSet<V>(map:haxe.ds.StringMap<V>, key:String, value:V):Void;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	@:rustReturn("Option<V>")
	public static function stringMapGetCloned<V>(map:haxe.ds.StringMap<V>, key:String):Null<V>;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function stringMapExists<V>(map:haxe.ds.StringMap<V>, key:String):Bool;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function stringMapRemoveExists<V>(map:haxe.ds.StringMap<V>, key:String):Bool;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function stringMapKeysOwned<V>(map:haxe.ds.StringMap<V>):Iterator<String>;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function stringMapValuesOwned<V>(map:haxe.ds.StringMap<V>):Iterator<V>;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function stringMapKeyValuesOwned<V>(map:haxe.ds.StringMap<V>):KeyValueIterator<String, V>;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function stringMapCloneInto<V>(dst:haxe.ds.StringMap<V>, src:haxe.ds.StringMap<V>):Void;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function stringMapDebugString<V>(map:haxe.ds.StringMap<V>):String;

	@:rustGeneric("V: Clone + Send + Sync + 'static + std::fmt::Debug")
	public static function stringMapClear<V>(map:haxe.ds.StringMap<V>):Void;
}
