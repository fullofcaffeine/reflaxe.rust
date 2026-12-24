// An untyped function read as a function type, without an untyped call (haxe_rust-nzxk).
class Main {
	static function half(v:Float):Float return v / 2;
	static function pick():Dynamic return half; // dynamic-usage-guard: allow the test holds untyped functions
	static function main() {
		var f = pick();
		Sys.println(f(3));
		var g:Int->Float = pick();
		Sys.println(g(5));
	}
}
