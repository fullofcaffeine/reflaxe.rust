/**
	A local shared with a closure (or with a try/catch) is updated in place by `+=` and increments
	(haxe_rust-42go). `name += "!"` on such a String used to emit an unassignable read and fail to compile.
**/
class Main {
	static function collect(parts:Array<String>):String {
		var out = "";
		try {
			for (part in parts)
				out += part;
		} catch (e:haxe.Exception) {
			out += "?";
		}
		return out;
	}

	static function main() {
		var name = "a";
		var count = 0;
		var grow = () -> {
			name += "!";
			count += 1;
		};
		grow();
		grow();
		Sys.println(name + " " + count);

		var tail = "t";
		var both = () -> {
			var r = (tail += "x");
			return r;
		};
		Sys.println(both() + " " + tail);

		var ticks = 0;
		var tick = () -> {
			var before = ticks++;
			ticks += 10;
			return before;
		};
		Sys.println(tick() + " " + tick() + " " + ticks);

		Sys.println(collect(["p", "q", "r"]));

		// The left side is read before the right side runs, even when the right side appends to it.
		var z = "z";
		var bump = () -> {
			z += "b";
			return "r";
		};
		var appendBump = () -> {
			z += bump();
		};
		appendBump();
		Sys.println(z);
		var y = "y";
		var by = () -> {
			y += "b";
			return "r";
		};
		var asValue = (y += by());
		Sys.println(asValue + " " + y);
	}
}
