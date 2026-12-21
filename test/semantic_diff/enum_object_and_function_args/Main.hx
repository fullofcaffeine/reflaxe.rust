/**
	Enum constructors whose arguments are an interface, a class with subclasses, a function, a nullable
	interface, an anonymous object, a map or Dynamic build and run (haxe_rust-t5jx); a switch reads each
	argument back, and a function stored in an enum argument or an array element is called directly.
**/
interface Named {
	function name():String;
}

class Shape implements Named {
	public function new() {}

	public function name():String
		return "shape";
}

class Square extends Shape {
	override public function name():String
		return "square";
}

enum Payload {
	ByIface(n:Named);
	ByBase(s:Shape);
	ByFn(f:Int->Int);
	ByAnon(o:{x:Int});
	ByMap(m:Map<String, Int>);
	ByDyn(d:Dynamic); // dynamic-usage-guard: allow tests an enum argument of type Dynamic
	ByNullIface(n:Null<Named>);
}

class Main {
	static function describe(p:Payload):String {
		return switch (p) {
			case ByIface(n): "iface " + n.name();
			case ByBase(s): "base " + s.name();
			case ByFn(f): "fn " + f(2);
			case ByAnon(o): "anon " + o.x;
			case ByMap(m): "map " + m.get("k");
			case ByDyn(d): "dyn " + d;
			case ByNullIface(n): "null iface " + (n == null ? "none" : n.name());
		}
	}

	static function main():Void {
		var all = [ByIface(new Square()), ByBase(new Square()), ByFn(x -> x * 10), ByAnon({x: 7}), ByMap(["k" => 3])];
		for (p in all)
			Sys.println(describe(p));
		Sys.println(describe(ByDyn(5)) + " " + describe(ByNullIface(null)) + " " + describe(ByNullIface(new Shape())));
		var sq = new Square();
		var f = (x:Int) -> x + 1;
		Sys.println(describe(ByBase(sq)) + " " + describe(ByFn(f)));
		var fns = [(x:Int) -> x * 2, (x:Int) -> x * 3];
		var pick = fns[1];
		Sys.println(fns[0](4) + " " + pick(4));
	}
}
