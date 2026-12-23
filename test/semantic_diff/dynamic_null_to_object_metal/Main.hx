interface Shape {
	function area():Int;
}

class Sq implements Shape {
	public var side:Int;

	public function new(side:Int)
		this.side = side;

	public function area():Int
		return side * side;
}

class BigSq extends Sq {}

class Owner {
	public var shape:Null<Shape> = null;
	public var poly:Null<Sq> = null;
	public var list:Null<Array<Int>> = null;

	public function new() {}
}

/** Null held in a `Dynamic` stays null when a nullable class or interface receives it (haxe_rust-v09w). **/
class Main {
	static function untypedNull():Dynamic // dynamic-usage-guard: allow A null held in Dynamic is what this program tests.
		return null;

	static function name(sq:Null<Sq>):String
		return sq == null ? "none" : "sq" + sq.side;

	static function main():Void {
		var none:Dynamic = untypedNull(); // dynamic-usage-guard: allow A null held in Dynamic is what this program tests.
		var sq:Null<Sq> = none;
		Sys.println(sq == null);
		var shape:Null<Shape> = none;
		Sys.println(shape == null);
		Sys.println(name(none));

		var owner = new Owner();
		owner.shape = new Sq(2);
		owner.poly = new BigSq(3);
		owner.list = [1];
		var open:Dynamic = owner; // dynamic-usage-guard: allow Writes through an untyped receiver are what this program tests.
		open.shape = shape;
		open.poly = sq;
		open.list = none;
		Sys.println(owner.shape == null);
		Sys.println(owner.poly == null);
		Sys.println(owner.list == null);
		open.shape = new BigSq(4);
		open.poly = new BigSq(5);
		Sys.println(owner.shape.area() + owner.poly.area());
	}
}
