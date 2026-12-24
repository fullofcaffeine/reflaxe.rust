/**
	The metal profile's side of `array_join_element_kinds` (haxe_rust-iy0q): metal stores `Null<String>`
	and nullable scalars as `Option`, which have no Rust `Display`, so `Array.join` and `Array.toString`
	format them, class values and nested arrays as `Std.string` does. `Std.string` of a metal
	`Null<String>` prints `null` or the text.
**/
class Point {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}

	public function toString():String {
		return "P" + x;
	}
}

class Main {
	static function main():Void {
		var words:Array<Null<String>> = ["x", null, "z"];
		Sys.println(words.join("+") + " " + words.toString());

		var maybeText:Null<String> = null;
		Sys.println(Std.string(maybeText) + " " + Std.string(words[0]));

		var maybe:Array<Null<Int>> = [1, null];
		Sys.println(maybe.join("-") + " " + maybe.toString());

		var points = [new Point(1), new Point(2)];
		Sys.println(points.join(" ") + " " + points.toString());

		var nested = [[new Point(3)], []];
		Sys.println(nested.toString() + " " + [["a"], ["b", "c"]].toString());

		var nestedWords:Array<Array<Null<String>>> = [[null, "q"]];
		Sys.println(nestedWords.join(";"));

		Sys.println([1, 2].join(",") + " " + [true].toString() + " " + ["s", "t"].join(""));

		var separator:Null<String> = "/";
		Sys.println(points.join(separator));

		var holes:Array<Null<Array<Int>>> = [[1], null];
		var pointHoles:Array<Array<Point>> = [null, [new Point(4)]];
		Sys.println(holes.toString() + " " + pointHoles.join(";"));
	}
}
