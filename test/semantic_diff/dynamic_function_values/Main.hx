class Holder {
	public var held:Int->Int;

	public function new(value:Dynamic) { // dynamic-usage-guard: allow the test reads functions back from untyped values
		held = value;
	}
}

/** Functions stored in untyped values and read back with their type (haxe_rust-sxgs). **/
class Main {
	static var shared:Int->Int;

	static function twice(f:Int->Int, n:Int):Int
		return f(f(n));

	static function back(value:Dynamic):Int->Int // dynamic-usage-guard: allow the test reads functions back from untyped values
		return value;

	static function main():Void {
		var base = 1;
		var f = (x:Int) -> x + base;
		var d:Dynamic = f; // dynamic-usage-guard: allow the test reads functions back from untyped values
		var g:Int->Int = d;
		Sys.println(g(2));
		Sys.println(twice(d, 2));
		Sys.println(back(d)(5));
		Sys.println(new Holder(d).held(6));
		shared = d;
		Sys.println(shared(7));
		var list:Array<Int->Int> = [d, g];
		list.push(d);
		Sys.println(list[0](8) + list[2](9));
		var later:Int->Int = x -> x;
		later = d;
		Sys.println(later(10));
		var record:{run:Int->Int} = {run: d};
		Sys.println(record.run(11));
		var maybe:Null<Int->Int> = d;
		Sys.println(maybe(12));
		var none:Dynamic = null; // dynamic-usage-guard: allow the test reads functions back from untyped values
		var missing:Null<Int->Int> = none;
		Sys.println(missing == null);
		var say:Dynamic = (text:String) -> Sys.println("say " + text); // dynamic-usage-guard: allow the test reads functions back from untyped values
		var typed:String->Void = say;
		typed("hi");
		base = 5;
		Sys.println(g(2));
	}
}
