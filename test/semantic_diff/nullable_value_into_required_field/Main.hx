/**
	A value typed `Null<T>` assigned to a field typed as a plain interface or as a class with subclasses
	(haxe_rust-majl). Such a field is stored as an optional value, and the assignment used to store
	"no value" whatever the value was, so the next read crashed. A real value must be kept, and a real
	null must still read back as null. Covers instance, constructor, inherited-field and
	polymorphic-receiver assignments, and values typed as a subclass.
**/
interface Named {
	function name():String;
}

class Shape implements Named {
	public function new() {}

	public function name():String {
		return "shape";
	}
}

class Square extends Shape {
	override public function name():String {
		return "square";
	}
}

class Holder {
	public var named:Named;
	public var shape:Shape;

	public function new(named:Null<Named>, shape:Null<Shape>) {
		this.named = named;
		this.shape = shape;
	}

	public function describe():String {
		var namedText = named == null ? "none" : named.name();
		var shapeText = shape == null ? "none" : shape.name();
		return namedText + "/" + shapeText;
	}
}

class SubHolder extends Holder {
	public function new() {
		super(null, null);
	}

	public function fill(named:Null<Named>, square:Null<Square>):Void {
		this.named = named;
		this.shape = square;
	}
}

class Main {
	static function maybeNamed(present:Bool):Null<Named> {
		return present ? new Shape() : null;
	}

	static function maybeSquare(present:Bool):Null<Square> {
		return present ? new Square() : null;
	}

	static function main():Void {
		var holder = new Holder(maybeNamed(true), maybeSquare(true));
		Sys.println(holder.describe());


		var someNamed:Null<Named> = new Square();
		var someShape:Null<Shape> = new Shape();
		holder.named = someNamed;
		holder.shape = someShape;
		Sys.println(holder.describe());

		var square:Null<Square> = maybeSquare(true);
		holder.shape = square;
		Sys.println(holder.shape.name());

		// Inside the class a real null is stored, and replaced before any read: reading a required field
		// that holds null, and storing null through a receiver whose class has subclasses, are a separate
		// design question.
		var sub = new SubHolder();
		sub.fill(null, maybeSquare(false));
		sub.fill(maybeNamed(true), maybeSquare(true));
		Sys.println(sub.describe());

		var viaBase:Holder = new SubHolder();
		viaBase.named = someNamed;
		viaBase.shape = maybeSquare(true);
		Sys.println(viaBase.describe());

	}
}
