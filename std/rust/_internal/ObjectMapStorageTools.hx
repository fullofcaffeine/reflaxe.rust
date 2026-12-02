package rust._internal;

/**
 * `rust._internal.ObjectMapStorageTools`
 *
 * Why
 * - `haxe.ds.ObjectMap` needs typed access to its Rust storage, and the operations need Rust trait
 *   bounds and ownership the Haxe surface cannot spell, so they live in a hand-written Rust helper.
 * - Each map kind owns its own helper module. The helper is copied into the generated crate only
 *   when this class survives dead-code elimination, so an unused map kind adds no Rust code and
 *   the helper never references map types that were removed.
 *
 * What
 * - A typed extern surface over `rust/native/object_map_storage*.rs`; callers stay strongly typed.
 *
 * How
 * - `@:native` binds this type to the generated helper module from `@:rustExtraSrc`.
 * - `@:rustGeneric(...)` preserves Rust trait constraints at the API boundary.
 */
#if rust_string_nullable
@:native("crate::object_map_storage_nullable::ObjectMapStorageTools")
@:rustExtraSrc("rust/native/object_map_storage_nullable.rs")
#else
@:native("crate::object_map_storage::ObjectMapStorageTools")
@:rustExtraSrc("rust/native/object_map_storage.rs")
#end
extern class ObjectMapStorageTools {
	@:rustGeneric("K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug")
	/**
	 * Computes the stable object-key id from a borrowed key reference.
	 *
	 * Why
	 * - `ObjectMap.set` needs the same key value for id computation and storage insert.
	 * - Borrowing here avoids consuming/moving the key before it is inserted.
	 */
	public static function objectMapKeyId<K:{}>(key:Ref<K>):String;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function objectMapSet<K:{}, V>(map:haxe.ds.ObjectMap<K, V>, id:String, key:K, value:V):Void;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	@:rustReturn("Option<V>")
	public static function objectMapGetCloned<K:{}, V>(map:haxe.ds.ObjectMap<K, V>, id:String):Null<V>;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function objectMapExists<K:{}, V>(map:haxe.ds.ObjectMap<K, V>, id:String):Bool;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function objectMapRemoveExists<K:{}, V>(map:haxe.ds.ObjectMap<K, V>, id:String):Bool;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function objectMapKeysOwned<K:{}, V>(map:haxe.ds.ObjectMap<K, V>):Iterator<K>;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function objectMapValuesOwned<K:{}, V>(map:haxe.ds.ObjectMap<K, V>):Iterator<V>;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function objectMapKeyValuesOwned<K:{}, V>(map:haxe.ds.ObjectMap<K, V>):KeyValueIterator<K, V>;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function objectMapCloneInto<K:{}, V>(dst:haxe.ds.ObjectMap<K, V>, src:haxe.ds.ObjectMap<K, V>):Void;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function objectMapDebugString<K:{}, V>(map:haxe.ds.ObjectMap<K, V>):String;

	@:rustGeneric([
		"K: hxrt::hxref::HxRefLike + Clone + Send + Sync + 'static + std::fmt::Debug",
		"V: Clone + Send + Sync + 'static + std::fmt::Debug"
	])
	public static function objectMapClear<K:{}, V>(map:haxe.ds.ObjectMap<K, V>):Void;
}
