interface Shape { function area(_:Int, scale:Int):Int; function name(_:String):String; }
class Base implements Shape {
	public function new() {}
	public function area(_:Int, scale:Int):Int return scale;
	public function name(_:String):String return "base " + _;
	public function pick<T>(_:T, other:T):T return other;
}
class Sub extends Base {
	override public function area(_:Int, scale:Int):Int return _ * scale + super.area(_, scale);
	override public function name(_) return "sub " + super.name(_);
	public dynamic function hook(_:Int):Int return _ + 1;
}
class Main {
	static function twice(_:Int):Int { _ += _; return _; }
	static function last(_:Int, _:String, n:Int):Int return n;
	static function drop(_:String):Int return 1;
	static function main() {
		var shapes:Array<Shape> = [new Base(), new Sub()];
		for (s in shapes) Sys.println(s.area(3, 4) + " " + s.name("x"));
		Sys.println(twice(4) + drop("z") + last(1, "q", 100) + new Sub().hook(1) + new Sub().pick(1, 2));
		var f = (_:Int) -> 7; var g = (_:Int) -> _ * 2; var two:(Int, Int) -> Int = (_, _) -> 9; Sys.println(two(1, 2)); var h:(Int, Int) -> Int = (_, b) -> b;
		Sys.println(f(1) + " " + g(3) + " " + h(1, 5)); Sys.println([1, 2].map(_ -> "k").join("")); for (_ in 0...2) Sys.println("loop");
	}
}
