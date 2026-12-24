import haxe.BoundaryTypes.StringBufAddBoundaryValue;
import rust.HxRef;
import rust.Ref;

/**
	`StringBuf` (reflaxe.rust std override)

	Why
	- Haxe's own class appends to a `String` field. Here a `String` is immutable shared text, so each append
	  would copy everything that is already in the buffer.

	What
	- The public surface of upstream: `add`, `addChar`, `addSub`, `length` and `toString`.

	How
	- Holds one growing Rust `String` in `string_buf_native.rs`. `toString` copies it into Haxe text.
	- The compiler turns a `StringBuf` that never leaves its function into a plain Rust `String`, without
	  this class (`TextAccumulatorAnalyzer`).
	- Uses `StringBufAddBoundaryValue` for `add(...)` so this file keeps the boundary explicit without
	  repeating raw untyped payload markers.
**/
class StringBuf {
	final buffer:HxRef<StringBufText>;

	/**
		The length of `this` StringBuf in characters.
	**/
	public var length(get, never):Int;

	public function new() {
		buffer = StringBufNative.create();
	}

	function get_length():Int {
		return StringBufNative.length(buffer);
	}

	public function add(x:StringBufAddBoundaryValue):Void {
		// Format first: `x.toString()` may run user code that uses this buffer (haxe_rust-f4vm).
		var text = Std.string(x);
		StringBufNative.push(buffer, text);
	}

	public function addChar(c:Int):Void {
		StringBufNative.pushChar(buffer, c);
	}

	public function addSub(s:String, pos:Int, ?len:Int):Void {
		var part = len == null ? s.substr(pos) : s.substr(pos, len);
		StringBufNative.push(buffer, part);
	}

	public function toString():String {
		return StringBufNative.text(buffer);
	}
}

@:native("crate::string_buf_native::Text")
private extern class StringBufText {}

/** The functions of `string_buf_native.rs`. **/
@:native("crate::string_buf_native::StringBufNative")
@:rustExtraSrc("haxe/native/string_buf_native.rs")
private extern class StringBufNative {
	static function create():HxRef<StringBufText>;
	static function push(buffer:Ref<HxRef<StringBufText>>, text:Ref<String>):Void;
	@:native("push_char") static function pushChar(buffer:Ref<HxRef<StringBufText>>, code:Int):Void;
	static function length(buffer:Ref<HxRef<StringBufText>>):Int;
	static function text(buffer:Ref<HxRef<StringBufText>>):String;
}
