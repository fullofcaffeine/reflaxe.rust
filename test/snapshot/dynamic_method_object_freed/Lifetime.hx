/**
	Tells whether Haxe objects still exist, through `native/lifetime.rs`.

	Haxe has no way to ask this. The Rust side keeps a weak reference, which does not keep the object alive.
**/
@:native("crate::lifetime::Lifetime")
@:rustExtraSrc("native/lifetime.rs")
extern class Lifetime {
	@:rustGeneric("T: Send + Sync + 'static")
	public static function watch<T>(object:T):Void;

	/** How many of the watched objects still exist. **/
	public static function alive():Int;
}
