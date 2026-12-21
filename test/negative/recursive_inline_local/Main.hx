/**
	An inline local function that calls itself is a Haxe error ("Inline function cannot be recursive").
	Haxe 4.3 reports it and keeps typing, and its macro API then recursed without end when the compiler
	read this body, so the compile hung instead of failing (haxe_rust-iuze).
**/
class Main {
	static function main():Void {
		inline function countDown(n:Int):Int return n == 0 ? 0 : countDown(n - 1);
		trace(countDown(3));
	}
}
