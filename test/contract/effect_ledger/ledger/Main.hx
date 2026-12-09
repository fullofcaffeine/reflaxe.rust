package ledger;

/**
	Fixture of `test/scripts/effect-ledger.test.js`: one program whose lowering leaves every kind of effect
	the ledger records (used module paths, including a `rust.*` one from application source, owned local
	arrays, an inferred value struct, two compiler-generated Dynamic boxes, optimized and skipped loops, an
	enum, the main class). The Dynamic fields and default argument in `Base` are for step 8d-3, which adds
	consumed Dynamic crossings to the ledger.
**/
class Main {
	static final shared:Dynamic = 41; // dynamic-usage-guard: allow fixture records Dynamic crossing effects per unit

	static function main() {
		var items:Array<Base> = [new Base(), new ChildA(), new ChildB()];
		for (item in items) {
			item.put(2);
			trace(item.label() + Std.string(item.d));
		}
		var b = new ChildB();
		b.more(5);
		trace(Std.string(shared));
		var total = 0;
		var numbers = [1, 2, 3];
		for (n in numbers)
			total += n;
		for (n in makeNumbers())
			total += n;
		trace(total);
		for (n in numbers)
			total += numbers.length;
		trace(total);
		var ratio:Dynamic = shared; // dynamic-usage-guard: allow fixture records Dynamic crossing effects per unit
		ratio /= 2;
		ratio /= 2;
		trace(Std.string(ratio));
		var p = new Point(3, 4);
		trace(p.x + p.y);
		trace(describe(Careful(2)));
		var maybe:rust.Option<Int> = Some(9);
		trace(switch (maybe) {
			case Some(v): v;
			case None: 0;
		});
	}

	static function makeNumbers():Array<Int> {
		return [4, 5];
	}

	static function describe(mode:Mode):String {
		return switch (mode) {
			case Fast: "fast";
			case Careful(level): "careful " + level;
		}
	}
}
