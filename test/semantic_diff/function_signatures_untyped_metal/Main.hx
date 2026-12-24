// Function signatures that differ in an untyped argument or result (haxe_rust-p906.8).
class Main {
	static function dyn(f:Dynamic->Void) f("x"); // dynamic-usage-guard: allow the test converts functions with untyped values
	static function give(f:Void->Dynamic) Sys.println(f()); // dynamic-usage-guard: allow the test converts functions with untyped values
	static function show(x:Dynamic):Int { Sys.println(x); return 1; } // dynamic-usage-guard: allow the test converts functions with untyped values
	static function main() { dyn(show); var s = function(i:Dynamic) { Sys.println(i); return 2; }; var g:Int->Void = s; g(4); var n = function():Int return 3; give(n); var strs = function(x:String) return x.length; var f2:String->Void = strs; f2("a"); } // dynamic-usage-guard: allow the test converts functions with untyped values
}
