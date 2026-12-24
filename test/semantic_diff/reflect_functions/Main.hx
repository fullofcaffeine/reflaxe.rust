// Reflect.isFunction, isObject, callMethod, makeVarArgs and compareMethods (haxe_rust-nzxk).
enum Color { Red; Rgb(r:Int); }
class Box { public var v:Int; public function new(v) this.v = v; public function get(add:Int) return v + add; }
class Main {
	static function sum(a:Int, b:Float):Float return a + b;
	static function other(a:Int, b:Float):Float return a - b;
	static function main() {
		var box = new Box(3);
		var values:Array<Dynamic> = [1, 1.5, true, "s", null, [1], {a: 1}, box, Red, Rgb(1), sum, Box, Color, () -> 1]; // dynamic-usage-guard: allow the test calls untyped functions
		Sys.println([for (v in values) Reflect.isFunction(v) ? "f" : "-"].join(""));
		Sys.println([for (v in values) Reflect.isObject(v) ? "o" : "-"].join(""));
		Sys.println(Reflect.callMethod(null, sum, [1, 2.5]));
		var name = Reflect.field({run: sum}, "run");
		Sys.println(Reflect.callMethod(null, name, [2, 3]));
		Sys.println(Reflect.callMethod(box, box.get, [4]));
		var joined:Dynamic = Reflect.makeVarArgs(function(all:Array<Dynamic>):Dynamic return all.length + ":" + all.join(",")); // dynamic-usage-guard: allow the test calls untyped functions
		Sys.println(joined(1, "b", null));
		Sys.println(joined());
		var log:Dynamic = Reflect.makeVarArgs(all -> Sys.println(all.length)); // dynamic-usage-guard: allow the test calls untyped functions
		log(1, 2);
		Sys.println(Reflect.isFunction(log));
		Sys.println(Reflect.callMethod(null, joined, ["x", "y"]));
		Sys.println(Reflect.compareMethods(sum, sum) + " " + Reflect.compareMethods(sum, other));
		var held = sum; var again = held;
		Sys.println(Reflect.compareMethods(held, again));
		var untyped1:Dynamic = held; var untyped2:Dynamic = held; // dynamic-usage-guard: allow the test calls untyped functions
		Sys.println(Reflect.compareMethods(untyped1, untyped2));
		var two:Int->Int->String = joined;
		Sys.println(two(5, 6));
	}
}
