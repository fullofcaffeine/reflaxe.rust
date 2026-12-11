/**
	The metal profile of `constructor_new_into_polymorphic_field` (haxe_rust-e4mv): a constructor's
	`new C()` into a field of a class with subclasses, or of an interface, becomes the trait object.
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

	public function new(label:String) {
		first = new Shape(label);
		this.second = new Shape("fixed");
		third = new Square(label);
		named = new Shape("named");
	}

	public function show():String {
		return first.name() + ", " + second.name() + ", " + third.name() + ", " + named.name();
	}
}

class Main {
	static function main():Void {
		Sys.println(new Holder("a").show());
		Sys.println(new Holder("b").show());
	}
}
