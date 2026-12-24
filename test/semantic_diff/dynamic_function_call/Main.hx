// Functions held in Dynamic: calls with other number types, fewer arguments, and another signature (haxe_rust-nzxk). // dynamic-usage-guard: allow doc text names the Haxe type
typedef Hook = {run:Int->String};
class Main {
	static function twice(x:Float):Float return x * 2;
	static function greet(name:String, ?mark:String):String return name + (mark == null ? "." : mark);
	static function main() {
		var f:Dynamic = twice; // dynamic-usage-guard: allow the test calls untyped functions
		Sys.println(f(1));
		Sys.println(f(1.25));
		var g:Dynamic = greet; // dynamic-usage-guard: allow the test calls untyped functions
		Sys.println(g("a"));
		Sys.println(g("a", "!"));
		var count = 0;
		var h:Dynamic = function() { count++; }; // dynamic-usage-guard: allow the test calls untyped functions
		h(); h();
		Sys.println(count);
		var text:String = g("typed", "?");
		Sys.println(text.length);
		var n:Float = f(4);
		Sys.println(n + 1);
		var add:Dynamic = (a:Int) -> (b:Int) -> a + b; // dynamic-usage-guard: allow the test calls untyped functions
		Sys.println(add(1)(2));
		var hook:Dynamic = {run: (i:Int) -> "ran " + i, label: "l"}; // dynamic-usage-guard: allow the test calls untyped functions
		Sys.println(hook.run(5));
		var back:Int->String = hook.run;
		Sys.println(back(6));
		var apply:Dynamic = function(fn:Dynamic, v:Dynamic):Dynamic return fn(v); // dynamic-usage-guard: allow the test calls untyped functions
		Sys.println(apply(twice, 3));
		Sys.println(f);
		try { var z:Dynamic = null; z(1); } catch (e:Dynamic) Sys.println("null call"); // dynamic-usage-guard: allow the test calls untyped functions
		try { var z:Dynamic = 3; z(1); } catch (e:Dynamic) Sys.println("not a function"); // dynamic-usage-guard: allow the test calls untyped functions
		var each:Dynamic = (items:Array<Int>, fn:Int->Void) -> for (i in items) fn(i); // dynamic-usage-guard: allow the test calls untyped functions
		each([1, 2], (i:Int) -> Sys.println("item " + i));
		each([3], (i:Float) -> Sys.println(i / 2));
		var half:Dynamic = (v:Float) -> v / 2; // dynamic-usage-guard: allow the test calls untyped functions
		var ofInt:Int->Float = half;
		Sys.println(ofInt(5));
	}
}
