/**
	`Array.join` and `Array.toString` format each element as `Std.string` does, for every element kind
	(haxe_rust-iy0q). The runtime's own join needs `Display` on the element type, which only scalars and
	strings have; arrays of classes, enums, nullable values and nested arrays did not compile. Enum
	elements now compile and format as `Std.string` formats an enum, which haxe_rust-a5e5 corrects, so
	they are not printed here yet.
**/
class Point {
	public final x:Int;
	public final y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}

	public function toString():String {
		return "(" + x + "," + y + ")";
	}
}

class Labelled extends Point {
	final label:String;

	public function new(label:String, x:Int, y:Int) {
		super(x, y);
		this.label = label;
	}

	override public function toString():String {
		return label + super.toString();
	}
}

class Holder {
	final items:Array<Point>;

	public function new(items:Array<Point>) {
		this.items = items;
	}

	public function describe(sep:String = "; "):String {
		return items.join(sep) + " " + items.toString();
	}
}

class Main {
	static function main():Void {
		var points = [new Point(1, 2), new Labelled("a", 3, 4)];
		Sys.println(points.join(" "));
		Sys.println(points.toString());

		var maybe:Array<Null<Int>> = [1, null, 3];
		Sys.println(maybe.join("-"));
		Sys.println(maybe.toString());

		var nested = [[1, 2], [], [3]];
		Sys.println(nested.join(";"));
		Sys.println(nested.toString());

		var words:Array<Null<String>> = ["x", null, "z"];
		Sys.println(words.join("+"));

		var flags = [true, false];
		Sys.println(flags.join("|") + " " + [1.5, 2.0].join(" "));

		var empty:Array<Point> = [];
		Sys.println("[" + empty.join(",") + "]" + empty.toString());

		var deep:Array<Array<Point>> = [[new Point(0, 0)], [], [new Labelled("b", 5, 6)]];
		Sys.println(deep.toString());
		Sys.println(deep.join(" / "));

		var triple = [[[new Point(7, 8)], []], [[new Point(9, 0)]]];
		Sys.println(triple.toString());

		var maybePoints:Array<Null<Point>> = [new Point(1, 1), null];
		Sys.println(maybePoints.join(" "));

		var maybeFlags:Array<Null<Bool>> = [true, null];
		Sys.println(maybeFlags.toString() + " " + [[1.5], [2.0, -0.25]].toString());

		var nestedWords:Array<Array<Null<String>>> = [["a", null], []];
		Sys.println(nestedWords.toString());

		var dynamics:Array<Dynamic> = [1, "two", 3.5, null]; // dynamic-usage-guard: allow an Array<Dynamic> keeps hxrt's own join
		Sys.println(dynamics.join("|") + " " + dynamics.toString());

		var holder = new Holder([new Point(2, 2), new Point(3, 3)]);
		Sys.println(holder.describe());
		Sys.println(holder.describe(","));
		for (round in 0...2)
			Sys.println(points.join("+") + round);

		// A null nested array prints `null`.
		var holes:Array<Array<Point>> = [[new Point(1, 0)], null];
		var intHoles:Array<Null<Array<Int>>> = [[1], null];
		Sys.println(holes.join(";") + " " + holes.toString() + " " + intHoles.join(";"));

		// The receiver is read, then the separator, then the elements, so the separator's push is joined.
		var growing = [new Point(5, 5)];
		Sys.println(growing.join({
			growing.push(new Point(6, 6));
			",";
		}));

		var dynamicSeparator:Dynamic = " ~ "; // dynamic-usage-guard: allow a Dynamic separator is converted to String
		Sys.println(points.join(dynamicSeparator));
	}
}
