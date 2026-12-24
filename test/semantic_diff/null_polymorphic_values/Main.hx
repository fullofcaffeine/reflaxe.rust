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
	public var sq:Sq;
	public var shape:Shape;

	public function new() {}

	public function lazySq():Sq {
		if (sq == null)
			sq = new BigSq(3);
		return sq;
	}

	public function lazyShape():Shape {
		if (shape == null)
			shape = new Sq(4);
		return shape;
	}
}

/**
	Null works for a class with subclasses and for an interface (haxe_rust-odta).

	Both are trait objects in Rust. They must hold null wherever a class without subclasses can.
**/
class Main {
	static var sharedSq:Sq;
	static var sharedShape:Shape;

	static function areaOf(sq:Sq):Int
		return sq == null ? 0 : sq.area();

	static function areaOfShape(shape:Shape):Int
		return shape == null ? 0 : shape.area();

	static function findSq(found:Bool):Sq {
		if (found)
			return new Sq(2);
		return null;
	}

	static function findShape(found:Bool):Shape
		return found ? new BigSq(5) : null;

	static function used(label:String, run:Void->Int):Void {
		var result = try Std.string(run()) catch (e:haxe.Exception) "caught";
		Sys.println(label + " " + result);
	}

	static function main():Void {
		var owner = new Owner();
		Sys.println(owner.sq == null);
		Sys.println(owner.shape != null);
		used("field", () -> owner.sq.area());
		Sys.println(owner.lazySq().area() + owner.lazyShape().area());
		Sys.println(owner.sq == null || owner.shape == null);
		owner.sq = null;
		owner.shape = null;
		Sys.println(owner.sq == null && owner.shape == null);

		Sys.println(sharedSq == null && sharedShape == null);
		if (sharedSq == null)
			sharedSq = new Sq(6);
		sharedShape = sharedSq;
		Sys.println(sharedShape.area());

		var local:Sq = null;
		var localShape:Shape = null;
		for (i in 0...2) {
			if (local == null)
				local = new Sq(i + 2);
			if (localShape == null)
				localShape = local;
		}
		Sys.println(local.area() + localShape.area());

		Sys.println(areaOf(null) + areaOf(new BigSq(2)) + areaOfShape(null) + areaOfShape(new Sq(3)));
		Sys.println(findSq(false) == null);
		Sys.println(findShape(false) == null);
		Sys.println(findSq(true).area() + findShape(true).area());

		var list:Array<Sq> = [new Sq(2), null];
		var shapes:Array<Shape> = [null, new BigSq(3)];
		Sys.println(list[1] == null && shapes[0] == null);
		Sys.println(list[0].area() + shapes[1].area());

		// Null stays null when it becomes a parent type, and two nulls are equal.
		var none:BigSq = null;
		var parent:Sq = none;
		var face:Shape = parent;
		Sys.println(parent == null && face == null);
		Sys.println(findSq(false) == findSq(false));
		used("null call", () -> face.area());
	}
}
