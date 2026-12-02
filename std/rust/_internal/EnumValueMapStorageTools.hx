package rust._internal;

/**
 * `rust._internal.EnumValueMapStorageTools`
 *
 * Why
 * - `haxe.ds.EnumValueMap` needs typed access to its Rust storage, and the operations need Rust trait
 *   bounds and ownership the Haxe surface cannot spell, so they live in a hand-written Rust helper.
 * - Each map kind owns its own helper module. The helper is copied into the generated crate only
 *   when this class survives dead-code elimination, so an unused map kind adds no Rust code and
 *   the helper never references map types that were removed.
 *
 * What
 * - A typed extern surface over `rust/native/enum_value_map_storage*.rs`; callers stay strongly typed.
 *
 * How
 * - `@:native` binds this type to the generated helper module from `@:rustExtraSrc`.
 * - `@:rustGeneric(...)` preserves Rust trait constraints at the API boundary.
 */
#if rust_string_nullable
@:native("crate::enum_value_map_storage_nullable::EnumValueMapStorageTools")
@:rustExtraSrc("rust/native/enum_value_map_storage_nullable.rs")
#else
@:native("crate::enum_value_map_storage::EnumValueMapStorageTools")
@:rustExtraSrc("rust/native/enum_value_map_storage.rs")
#end
extern class EnumValueMapStorageTools {
	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function enumValueMapSet<K:EnumValue, V>(map:haxe.ds.EnumValueMap<K, V>, id:String, key:K, value:V):Void;

	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	@:rustReturn("Option<V>")
	public static function enumValueMapGetCloned<K:EnumValue, V>(map:haxe.ds.EnumValueMap<K, V>, id:String):Null<V>;

	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function enumValueMapExists<K:EnumValue, V>(map:haxe.ds.EnumValueMap<K, V>, id:String):Bool;

	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function enumValueMapRemoveExists<K:EnumValue, V>(map:haxe.ds.EnumValueMap<K, V>, id:String):Bool;

	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function enumValueMapKeysOwned<K:EnumValue, V>(map:haxe.ds.EnumValueMap<K, V>):Iterator<K>;

	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function enumValueMapValuesOwned<K:EnumValue, V>(map:haxe.ds.EnumValueMap<K, V>):Iterator<V>;

	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function enumValueMapKeyValuesOwned<K:EnumValue, V>(map:haxe.ds.EnumValueMap<K, V>):KeyValueIterator<K, V>;

	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function enumValueMapCloneInto<K:EnumValue, V>(dst:haxe.ds.EnumValueMap<K, V>, src:haxe.ds.EnumValueMap<K, V>):Void;

	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function enumValueMapDebugString<K:EnumValue, V>(map:haxe.ds.EnumValueMap<K, V>):String;

	@:rustGeneric([
		"K: Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function enumValueMapClear<K:EnumValue, V>(map:haxe.ds.EnumValueMap<K, V>):Void;
}
