/**
	`Std.string`, string concatenation, interpolation, and `+=` call an object's `toString`, as Haxe does
	(haxe_rust-4uuz). They used to print a Rust type marker such as `<Dynamic:...>`.

	Covered: a class with `toString`, a null instance, an inherited `toString`, an override reached through
	a base-typed value, an interface-typed value, a generic class, `this` inside a method and inside its
	inherited copies, `new C()` values, `haxe.Exception`, a private `toString` (own and inherited), and
	nullable base-class and interface values. Printing through `Sys.println(obj)` and Dynamic values is
	covered by `dynamic_to_string`; typed arrays and enum values are still haxe_rust-f3dc.
**/
interface Named {
	function toString():String;
}

class Point implements Named {
	public var x:Int;

	public function new(x:Int) {
		this.x = x;
	}

	public function toString():String {
		return "Point(" + x + ")";
	}

	public function describe():String {
		return "I am " + this + " / " + Std.string(this);
	}
}

class Point3 extends Point {
	override public function toString():String {
		return "Point3(" + x + ")";
	}
}

class Inherits extends Point {}

class Solo {
	public var tag:String;

	public function new(tag:String) {
		this.tag = tag;
	}

	public function toString():String {
		return "Solo:" + tag;
	}
}

class Box<T> {
	public var value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function toString():String {
		return "Box";
	}
}

class Priv {
	public function new() {}

	function toString():String {
		return "priv";
	}
}

class PrivBase {
	public function new() {}

	function toString():String {
		return "privbase";
	}
}

class PrivKid extends PrivBase {}

class Main {
	static function main() {
		var solo = new Solo("a");
		var nothing:Solo = null;
		Sys.println(Std.string(solo) + " " + Std.string(nothing) + " " + ("n=" + nothing));
		var inherited:Point = new Inherits(5);
		Sys.println('interp ${inherited} and ${solo}');
		var named:Named = new Point3(6);
		Sys.println("named " + named);
		Sys.println(new Box<Int>(1) + " " + new Box<String>("s"));
		var text = "acc:";
		text += solo;
		text += new Point(7);
		Sys.println(text);
		Sys.println(new Point(8).describe());
		Sys.println(new Point3(9).describe());
		Sys.println(new Inherits(10).describe());
		Sys.println(Std.string(new haxe.Exception("boom")));
		var base:Point = new Point3(11);
		Sys.println("base " + base + " " + Std.string(base));

		// A private toString, own and inherited, called from another module.
		var hidden = new Priv();
		Sys.println("private " + hidden + " " + Std.string(hidden) + " " + new PrivKid());

		// Nullable base-class and interface values.
		var noPoint:Null<Point> = null;
		var noName:Null<Named> = null;
		var somePoint:Null<Point> = new Point3(12);
		Sys.println("nullable " + noPoint + " " + noName + " " + somePoint);
	}
}
