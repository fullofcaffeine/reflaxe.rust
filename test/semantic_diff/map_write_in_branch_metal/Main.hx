/** Writes to a map of untyped values, used as values in branches (haxe_rust-571p). **/
class Main {
	static function branch(m:Map<String, Dynamic>, n:Int, s:String):Dynamic { // dynamic-usage-guard: allow the test stores untyped map values
		var d:Dynamic = if (n == 0) { // dynamic-usage-guard: allow the test stores untyped map values
			m["q"] = s;
		} else "else";
		return d;
	}

	static function ternary(m:Map<String, Dynamic>, n:Int, s:String):Dynamic // dynamic-usage-guard: allow the test stores untyped map values
		return n == 0 ? m["q"] = s : n == 1 ? m["i"] = n : "else";

	static function chosen(m:Map<String, Dynamic>, n:Int, s:String):Dynamic { // dynamic-usage-guard: allow the test stores untyped map values
		var d:Dynamic = switch (n) { // dynamic-usage-guard: allow the test stores untyped map values
			case 0: m["q"] = s;
			case 1: m["r"] = n;
			default: "else";
		};
		return d;
	}

	static function nullable(m:Map<String, Null<Int>>, n:Int):Null<Int>
		return if (n == 0) {
			m["n"] = n + 5;
		} else null;

	static function main():Void {
		var m:Map<String, Dynamic> = new Map(); // dynamic-usage-guard: allow the test stores untyped map values
		var numbers:Map<String, Null<Int>> = new Map();
		for (n in 0...3) {
			Sys.println(branch(m, n, "a"));
			Sys.println(ternary(m, n, "b"));
			Sys.println(chosen(m, n, "c"));
			Sys.println(nullable(numbers, n));
		}
		Sys.println(m["q"]);
		Sys.println(m["i"]);
		Sys.println(m["r"]);
		Sys.println(numbers["n"]);
	}
}
