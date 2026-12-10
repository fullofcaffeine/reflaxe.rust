/**
	Haxe methods whose Rust names are also methods of the trait-object carrier (`Arc<dyn Trait>`, hxrt's
	`HxDynRef`): `clone`, `toOwned`, `asRef`, `isNull`, `ptrEq`, `into`, `drop`. Through a base-class or
	interface reference, method-call syntax found the carrier's method first, so `shape.clone()` returned the
	same object instead of a copy (haxe_rust-h1s7). Each call must run the Haxe method. The trait name of
	`typeId` must not meet the compiler's own `__hx_type_id` trait method.
**/
interface Named {
	function toOwned():String;
	function isNull():Bool;
	function label():String;
}

class Shape implements Named {
	public final name:String;

	public function new(name:String) {
		this.name = name;
	}

	public function clone():Shape {
		return new Shape(name + "-copy");
	}

	public function toOwned():String {
		return "owned " + name;
	}

	public function asRef():String {
		return "ref " + name;
	}

	public function isNull():Bool {
		return name == "";
	}

	public function ptrEq(other:Shape):Bool {
		return name == other.name;
	}

	public function into(prefix:String):String {
		return prefix + name;
	}

	public function label():String {
		return "shape " + name;
	}

	public function drop():String {
		return "dropped " + name;
	}

	public function typeId():Int {
		return 1;
	}
}

class Square extends Shape {
	public function new(name:String) {
		super(name);
	}

	override public function clone():Shape {
		return new Square(name + "-sq");
	}

	override public function isNull():Bool {
		return false;
	}

	override public function label():String {
		return "square " + name;
	}

	override public function typeId():Int {
		return 2;
	}
}

class Main {
	static function main():Void {
		var base:Shape = new Square("a");
		var copy = base.clone();
		Sys.println(copy.label() + " " + (copy == base));
		Sys.println(base.toOwned() + "; " + base.asRef() + "; " + base.isNull() + "; " + base.ptrEq(copy) + "; " + base.into("> "));

		Sys.println(base.drop() + " " + base.typeId());

		var plain:Shape = new Shape("");
		Sys.println(plain.clone().label() + " " + plain.isNull());

		var square = new Square("b");
		Sys.println(square.clone().label() + " " + square.isNull());

		var named:Named = new Square("c");
		Sys.println(named.toOwned() + " " + named.isNull() + " " + named.label());

		var maybe:Null<Shape> = new Shape("d");
		Sys.println(maybe.clone().label());
	}
}
