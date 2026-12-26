class Box<T> {
	var items:Array<Null<T>> = [];
	public function new(x:T) { items.push(x); items.push(null); }
	public function text():String { var d:Array<Dynamic> = cast items.copy(); d.push("end"); return d.length + " " + (d[1] == null) + " " + d[2]; } // dynamic-usage-guard: allow the untyped array this test is about
}
class Main {
	static function size<T>(a:Array<T>, x:T):Int return a.length;
	static function main() { Sys.println(new Box(1).text()); Sys.println(new Box("a").text());
		var d:Array<Dynamic> = [1, 2, 3]; // dynamic-usage-guard: allow the untyped array this test is about
		Sys.println(size([for (v in d) (v : Int)], 2) + size(d, d[0]));
	}
}
