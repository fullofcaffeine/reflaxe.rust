enum Color { Red; Rgb(r:Int); }
class Gen<T> {
	public var n = 1;
	public var value:T;
	public var list:Array<T>;
	public var maybe:Null<T> = null;
	public var run:() -> T;
	public var join:(T, Int) -> String;
	public function new(value:T) {
		this.value = value;
		list = [value];
		run = () -> this.value;
		join = (given, count) -> Std.string(given) + count;
	}
	public function own():Dynamic return Reflect.field(this, "value"); // dynamic-usage-guard: allow the test reads a field by name
}
class Kid extends Gen<Int> { public function new() super(8); }
class Pair<A, B> { public var make:A -> B; public function new(make:A -> B) this.make = make; }
class Main {
	static function untypedUse(object:Dynamic):String { // dynamic-usage-guard: allow the test uses untyped objects
		var before = Std.string(object.run()) + object.join(object.value, 2) + object.list;
		return before + object.maybe + object.n;
	}
	static function main() {
		var number = new Gen(4);
		Sys.println(untypedUse(number));
		Sys.println(untypedUse(new Gen("s")));
		Sys.println(untypedUse(new Gen(Rgb(3))));
		Sys.println(untypedUse(new Kid()));
		Sys.println(Reflect.isFunction(Reflect.field(number, "run")));
		Sys.println(Reflect.field(number, "value") + 1);
		Sys.println(Reflect.field(new Gen(Red), "value"));
		Sys.println(Reflect.field(new Gen("text"), "list"));
		Sys.println(Reflect.field(number, "maybe"));
		Sys.println(number.own());
		var pair:Dynamic = new Pair((x:Int) -> "v" + x); // dynamic-usage-guard: allow the test calls an untyped function variable
		Sys.println(pair.make(6));
		var untypedNumber:Dynamic = number; // dynamic-usage-guard: allow the test writes a function variable by name
		untypedNumber.run = () -> 50;
		Sys.println(number.run() + 1);
	}
}
