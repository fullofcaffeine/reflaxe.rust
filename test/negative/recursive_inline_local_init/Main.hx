/**
	The recursive inline local function of `recursive_inline_local`, inside a static initializer. Haxe's
	macro API encodes a class's `__init__` body on every `ref.get()`, so the compile hung before any field
	body was read (haxe_rust-iuze).
**/
class Main {
	static var total = 0;

	static function __init__():Void {
		inline function countDown(n:Int):Int return n == 0 ? 0 : countDown(n - 1);
		total = countDown(3);
	}

	static function main():Void {
		trace(total);
	}
}
