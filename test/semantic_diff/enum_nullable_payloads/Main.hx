enum Opt<T> { Has(v:Null<T>, n:Int); Nothing; }
enum Row<T> { Cells(items:Array<Null<T>>, name:String); None; }
class Log<T> {
	var lines:Array<Dynamic> = []; // dynamic-usage-guard: allow the program holds untyped values
	public function new() {}
	public function add(row:Row<T>, opt:Opt<T>):Void { lines.push(row); lines.push(opt); }
	public function text():String return lines.join(";");
}
class Main {
	static function untyped_<A>(value:A):Dynamic return value; // dynamic-usage-guard: allow the program holds untyped values
	static function row<U>(a:Null<U>, b:Null<U>):Row<U> return Cells([a, b], "r");
	static function show<U>(r:Row<U>):String { var d:Dynamic = r; return "" + d; } // dynamic-usage-guard: allow the program holds untyped values
	static function count<U>(r:Row<U>):Int return switch (r) { case Cells(items, _): items.filter(i -> i != null).length; case None: 0; }
	static function main() {
		Sys.println(untyped_(row("a", null))); Sys.println(untyped_(row(1, null))); Sys.println(show(row(null, 2.5)));
		Sys.println(count(row("a", null)) + " " + count(row(null, null)));
		var l = new Log<String>(); l.add(row("x", null), Has(null, 1)); l.add(None, Has("y", 2)); Sys.println(l.text());
		var k = new Log<Int>(); k.add(row(4, null), Has(5, 1)); k.add(None, Nothing); Sys.println(k.text());
		Sys.println(untyped_([row("a", null)]));
	}
}
