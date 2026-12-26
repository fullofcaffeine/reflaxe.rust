enum Color { Red; Rgb(value:Int); }
class Point { final x:Int; public function new(x) this.x = x; public function toString() return "P" + x; }
abstract Colors(Array<Color>) from Array<Color> { public var size(get, never):Int; function get_size() return this.length; }
abstract Points(Array<Point>) from Array<Point> {}
abstract Numbers(Array<Int>) from Array<Int> {}
abstract Rows(Array<Array<Color>>) from Array<Array<Color>> {}
class Main {
	static function main() {
		var colors:Colors = [Red, Rgb(2)];
		var value:Dynamic = colors; // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(value);
		Sys.println(colors.size + " " + Std.string(colors));
		var points:Points = [new Point(1), new Point(2)];
		var untypedPoints:Dynamic = points; // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(untypedPoints);
		var numbers:Numbers = [1, 2];
		var untypedNumbers:Dynamic = numbers; // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(untypedNumbers);
		var rows:Rows = [[Red], []];
		var untypedRows:Dynamic = rows; // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(untypedRows);
		var list:Array<Colors> = [colors, [Red]];
		Sys.println(list);
	}
}
