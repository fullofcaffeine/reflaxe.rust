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

	public function new() {}
}

/**
	Untyped code stores a subclass in a class field (haxe_rust-v09w).

	The classes are in the root package, and nothing else in this program converts to `Shape` or `Sq`.
	Another conversion would hide a class that the field write itself does not register.
**/
class Main {
	static function main():Void {
		var owner = new Owner();
		var open:Dynamic = owner; // dynamic-usage-guard: allow Untyped writes are what this program tests.
		open.shape = new BigSq(4);
		open.poly = new BigSq(5);
		Sys.println(owner.shape.area());
		Sys.println(owner.poly.area());
	}
}
