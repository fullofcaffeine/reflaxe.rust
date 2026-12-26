class Main {
	static function plain(f:Float):String return switch f { case 0: "zero"; case 1 | 2: "few"; case 2.5: "half"; case -1: "minus"; case _: "other"; }
	static function nullable(f:Null<Float>):String return switch f { case null: "null"; case 0: "zero"; case 1.5 | 3: "odd"; case x if (x > 9): "big"; case _: "other"; }
	static function pair(a:Null<Float>, b:Float):String return switch [a, b] { case [0, _]: "a0"; case [_, 1]: "b1"; case [null, _]: "none"; case [2, 2.5]: "both"; case _: "-"; }
	static function count(f:Float):Int { switch (f) { case 3: return 3; default: } return 0; }
	static function main() {
		Sys.println([0, 1, 2, 2.5, -1, 7, -0.0].map(plain).join(" "));
		var all:Array<Null<Float>> = [null, 0, 1.5, 3, 10, 4]; Sys.println(all.map(nullable).join(" "));
		Sys.println([pair(0, 5), pair(4, 1), pair(null, 3), pair(2, 2.5), pair(2, 2)].join(" ") + count(3) + count(4));
		Sys.println(plain(Math.NaN));
	}
}
