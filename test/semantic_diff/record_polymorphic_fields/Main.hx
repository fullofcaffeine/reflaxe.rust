/**
	Record fields typed as an interface or as a class with subclasses (haxe_rust-kgfn). A record stores its
	fields as Dynamic values, so a concrete class written to such a field must read back through the
	field's own type: in a literal, by assignment, after reassignment, and in an array of records.
**/
interface Shape {
	function area():Int;
}

class Sq implements Shape {
	public var side:Int;

	public function new(side:Int) {
		this.side = side;
	}

	public function area():Int {
		return side * side;
	}

	public function name():String {
		return "sq";
	}
}

class Sub extends Sq {
	public function new(side:Int) {
		super(side);
	}

	override public function name():String {
		return "sub";
	}
}

typedef Slot = {
	var shape:Shape;
	var poly:Sq;
	var maybe:Null<Shape>;
}

class Main {
	static function make():Slot {
		return {shape: new Sq(2), poly: new Sub(3), maybe: null};
	}

	static function main():Void {
		var slot = make();
		Sys.println(slot.shape.area() + " " + slot.poly.name() + " " + slot.poly.side + " " + (slot.maybe == null));
		slot.shape = new Sub(4);
		slot.poly = new Sq(5);
		slot.maybe = new Sq(6);
		Sys.println(slot.shape.area() + " " + slot.poly.name() + " " + slot.maybe.area());
		slot.poly = new Sub(7);
		Sys.println(slot.poly.name() + " " + slot.poly.area());
		var shapes:Array<Slot> = [make(), {shape: new Sub(1), poly: new Sq(1), maybe: new Sub(8)}];
		for (item in shapes)
			Sys.println(item.shape.area() + " " + item.poly.name() + " " + (item.maybe == null ? "none" : "" + item.maybe.area()));
		var anon:{s:Shape} = {s: new Sq(9)};
		anon.s = new Sub(10);
		Sys.println(anon.s.area());
	}
}
