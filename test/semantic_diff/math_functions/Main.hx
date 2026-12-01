/**
	Every Haxe `Math` static gives Haxe's result (haxe_rust-hx8t), and `Std.random` stays in range
	(haxe_rust-ykmn). Floats print as integers scaled by a million, because float-to-string formatting
	differs between Haxe targets.
**/
class Main {
	static function micro(x:Float):String {
		return Std.string(Math.round(x * 1000000));
	}

	static function main() {
		// Rounding: Int results, halves round up (toward positive infinity).
		Sys.println(Math.round(2.5));
		Sys.println(Math.round(-2.5));
		Sys.println(Math.round(-2.6));
		Sys.println(Math.floor(-1.5));
		var ceiling:Int = Math.ceil(-1.5);
		Sys.println(ceiling);
		Sys.println(micro(Math.fround(2.5)));
		Sys.println(micro(Math.ffloor(2.7)));
		Sys.println(micro(Math.fceil(2.1)));

		// Single-argument functions, with a Float and an Int argument.
		Sys.println(micro(Math.sqrt(2.0)));
		Sys.println(micro(Math.sqrt(16)));
		Sys.println(micro(Math.abs(-3.5)));
		Sys.println(micro(Math.abs(-4)));
		Sys.println(micro(Math.sin(0.5)));
		Sys.println(micro(Math.cos(0.5)));
		Sys.println(micro(Math.tan(0.5)));
		Sys.println(micro(Math.asin(0.5)));
		Sys.println(micro(Math.acos(0.5)));
		Sys.println(micro(Math.atan(0.5)));
		Sys.println(micro(Math.exp(1.0)));
		Sys.println(micro(Math.log(2.0)));

		// Two-argument functions.
		Sys.println(micro(Math.pow(2.0, 10.0)));
		Sys.println(micro(Math.pow(2, 0.5)));
		Sys.println(micro(Math.atan2(1.0, 2.0)));
		Sys.println(micro(Math.min(1.5, -2.0)));
		Sys.println(micro(Math.max(1.5, -2.0)));
		Sys.println(micro(Math.min(3, 7)));

		// NaN and infinity.
		Sys.println(Math.isNaN(Math.min(1.0, Math.NaN)));
		Sys.println(Math.isNaN(Math.max(Math.NaN, 1.0)));
		Sys.println(Math.isNaN(Math.sqrt(-1.0)));
		Sys.println(Math.isFinite(1.0));
		Sys.println(Math.isFinite(Math.POSITIVE_INFINITY));
		Sys.println(Math.isNaN(Math.NaN));

		// Random values stay in their ranges.
		var inRange = true;
		for (_ in 0...1000) {
			var r = Math.random();
			var i = Std.random(10);
			if (r < 0 || r >= 1 || i < 0 || i >= 10)
				inRange = false;
		}
		Sys.println(inRange);
		Sys.println(Std.random(1));
		Sys.println(Std.random(0));
		var limit:Null<Int> = 1;
		Sys.println(Std.random(limit));

		// Math functions and Std.random as function values.
		var root = Math.sqrt;
		Sys.println(micro(root(16)));
		var roots = [1.0, 4.0, 9.0].map(Math.sqrt);
		Sys.println(micro(roots[2]));
		var larger = Math.max;
		Sys.println(micro(larger(1.5, 2.5)));
		var rounder = Math.round;
		Sys.println(rounder(-2.5));
		var draw = Math.random;
		var drawn = draw();
		Sys.println(drawn >= 0 && drawn < 1);
		var pick = Std.random;
		Sys.println(pick(1));

		// A discarded call still compiles without a warning.
		Math.sqrt(2.0);
	}
}
