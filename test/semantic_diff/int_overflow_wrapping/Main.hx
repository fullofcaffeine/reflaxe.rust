/**
	Haxe `Int` is a 32-bit integer whose `+`, `-`, `*`, unary minus, `++`/`--`, and compound assignments
	wrap on overflow on every target (haxe_rust-s4z6). The semantic-diff runner builds the generated crate
	in debug mode, where Rust would otherwise panic on `i32` overflow.

	The first half parses its edge values at run time. The second half seeds the arithmetic from literals,
	`static inline var` and `static final` constants: Haxe does not fold Int arithmetic that overflows, so
	rustc sees constant arithmetic that overflows, which its `arithmetic_overflow` lint rejects in every
	build unless the generated crate allows it.
**/
class Counter {
	public var value:Int = 0;

	public function new() {}
}

class Main {
	static inline var BIG = 0x7fffffff;
	static final SEED = 2147483647;

	static function hash(text:String):Int {
		var h = 0;
		for (i in 0...text.length)
			h = h * 31 + StringTools.fastCodeAt(text, i);
		return h;
	}

	static function main() {
		var max:Int = Std.parseInt("2147483647");
		var min:Int = Std.parseInt("-2147483648");
		Sys.println(max + 1);
		Sys.println(min - 1);
		Sys.println(max * 2);
		Sys.println(-min);
		var up = max;
		up++;
		Sys.println(up);
		var down = min;
		down--;
		Sys.println(down);
		var acc = max;
		acc += max;
		Sys.println(acc);
		acc *= 3;
		Sys.println(acc);
		acc -= min;
		Sys.println(acc);
		Sys.println(hash("the quick brown fox jumps over the lazy dog"));
		Sys.println(2147483647);
		Sys.println(-2147483648);

		var literal = 2147483647;
		Sys.println(literal + 1);
		var fnv = 0x811c9dc5;
		fnv = fnv * 16777619;
		Sys.println(fnv);
		Sys.println(SEED + 1);
		Sys.println(BIG * 2);
		var lowest = -2147483648;
		Sys.println(-lowest);
		var sum = 0;
		sum += literal;
		sum += literal;
		Sys.println(sum);
		var cells = [literal];
		cells[0] += 1;
		Sys.println(cells[0]);
		var counter = new Counter();
		counter.value = literal;
		counter.value++;
		Sys.println(counter.value);
	}
}
