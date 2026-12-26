// An array inside untyped data, kept in a variable, passed on, or missing.
class Item {
	public var n:Int;

	public function new(n:Int) this.n = n;

	public function toString():String return "#" + n;
}

class Main {
	static function size(items:Array<Dynamic>):Int return items == null ? -1 : items.length; // dynamic-usage-guard: allow an array of untyped data

	static function main() {
		var d:Dynamic = {list: [1, 2], texts: ["a", null], objects: [new Item(3)], rows: [[1], [2, 3]], mixed: ([1, "x"] : Array<Dynamic>), none: (null : Array<Int>)}; // dynamic-usage-guard: allow untyped data
		var list:Array<Dynamic> = d.list; // dynamic-usage-guard: allow metal asks for the type
		Sys.println(Std.string(list[1]));
		var texts:Array<Dynamic> = d.texts; // dynamic-usage-guard: allow metal asks for the type
		Sys.println(Std.string(texts[0]) + Std.string(texts[1]));
		var objects:Array<Dynamic> = d.objects; // dynamic-usage-guard: allow an array of untyped data
		Sys.println(Std.string(objects[0]) + " " + objects[0].n);
		var rows:Array<Dynamic> = d.rows; // dynamic-usage-guard: allow an array of untyped data
		Sys.println(Std.string(rows[1]) + " " + rows[1][1] + " " + rows.length);
		var mixed:Array<Dynamic> = d.mixed; // dynamic-usage-guard: allow an array of untyped data
		mixed.push(2.5);
		Sys.println(Std.string(d.mixed));
		Sys.println([size(d.list), size(d.mixed), size(d.none), size(d.missing)]);
		for (row in rows)
			Sys.println(Std.string(row));
	}
}
