/**
	A constructor that assigns `new C()` to a field typed as `C` when `C` has subclasses, or to an
	interface field (haxe_rust-e4mv). The constructor builds such fields in its struct literal, and a
	`new` of the field's own class must still become the field's trait object. Covers the unqualified
	and `this.` forms, constructor arguments passed to `new`, a subclass instance, an interface, and a
	`new` inside a type check or an unsafe cast.
**/
interface Named {
	function name():String;
}

class Shape implements Named {
	var label:String;

	public function new(label:String) {
		this.label = label;
	}

	public function name():String {
		return "shape " + label;
	}
}

class Square extends Shape {
	override public function name():String {
		return "square " + label;
	}
}

class Holder {
	var first:Shape;
	var second:Shape;
	var third:Shape;
	var named:Named;
	var checked:Named;
	var casted:Shape;

	public function new(label:String) {
		first = new Shape(label);
		this.second = new Shape("fixed");
		third = new Square(label);
		named = new Shape("named");
		checked = (new Square("checked") : Named);
		casted = cast new Shape("cast");
	}

	public function show():String {
		return first.name() + ", " + second.name() + ", " + third.name() + ", " + named.name() + ", " + checked.name() + ", " + casted.name();
	}
}

class Main {
	static function main():Void {
		Sys.println(new Holder("a").show());
		Sys.println(new Holder("b").show());
	}
}
