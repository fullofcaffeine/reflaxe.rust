/**
	Haxe's `Std`, as the Rust target sees it.

	Why
	- Haxe declares that `downcast` returns a plain `S`, although it returns null for an object of another
	  class. In metal a plain class type is never null, so `var book = Std.downcast(item, Book)` stopped the
	  program before it could test `book == null`.

	What
	- The same public API. In metal the result of `downcast` is `Null<S>`. In portable a plain class type
	  holds null already, and the signature stays Haxe's own, also for programs that use `@:nullSafety`.

	How
	- The compiler lowers each call, so this file generates no Rust. Haxe's documentation of each function
	  applies unchanged.
**/
extern class Std {
	@:deprecated('Std.is is deprecated. Use Std.isOfType instead.')
	static function is(v:Dynamic, t:Dynamic):Bool; // dynamic-usage-guard: allow Haxe's signature

	static function isOfType(v:Dynamic, t:Dynamic):Bool; // dynamic-usage-guard: allow Haxe's signature

	#if (reflaxe_rust_profile == "metal")
	static function downcast<T:{}, S:T>(value:T, c:Class<S>):Null<S>;
	#else
	static function downcast<T:{}, S:T>(value:T, c:Class<S>):S;
	#end

	@:deprecated('Std.instance() is deprecated. Use Std.downcast() instead.')
	static function instance<T:{}, S:T>(value:T, c:Class<S>):S;

	static function string(s:Dynamic):String; // dynamic-usage-guard: allow Haxe's signature

	static function int(x:Float):Int;

	static function parseInt(x:String):Null<Int>;

	static function parseFloat(x:String):Float;

	static function random(x:Int):Int;
}
