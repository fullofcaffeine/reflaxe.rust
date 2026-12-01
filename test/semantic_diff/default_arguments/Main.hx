/**
	Omitted arguments, and skipped optional arguments (which Haxe passes as a literal `null`), take the
	declared default on direct calls (haxe_rust-dp9c): instance and static methods, constructors, and
	`super(...)` calls, including a `Dynamic`-typed constructor default. Calls through an interface, an
	override with a different default, function values, and run-time nulls are haxe_rust-m3p7.
**/
class Shape {
	public var size:Int;
	public var name:String;

	public function new(size:Int = 8, name:String = "shape") {
		this.size = size;
		this.name = name;
	}

	public function grow(by:Int = 1):Int {
		size += by;
		return size;
	}

	public function scale(factor:Float = 1.5):Float {
		return size * factor;
	}

	public function describe(?prefix:String, count:Int = 2, loud:Bool = true):String {
		var text = (prefix == null ? "none" : prefix) + ":" + Std.string(count);
		return loud ? text + "!" : text;
	}

	public static function make(size:Int = 10):Shape {
		return new Shape(size);
	}
}

class Holder {
	public var value:Dynamic; // dynamic-usage-guard: allow fixture checks a Dynamic-typed constructor default

	public function new(value:Dynamic = 77) { // dynamic-usage-guard: allow fixture checks a Dynamic-typed constructor default
		this.value = value;
	}
}

class DefaultHolder extends Holder {
	public function new() {
		super();
	}
}

class Pair {
	public var n:Int;
	public var s:String;

	public function new(n:Int = 4, s:String = "q") {
		this.n = n;
		this.s = s;
	}

	public function join(n:Int = 3, s:String = "d"):String
		return s + ":" + Std.string(n);

	public static function joinStatic(n:Int = 3, s:String = "d"):String
		return s + ":" + Std.string(n);

	public function lead(?a:String, b:Int = 9, ?c:Float, d:Bool = false):String
		return Std.string(a) + "," + Std.string(b) + "," + (c == null ? "null" : Std.string((c : Float))) + "," + Std.string(d);
}

class NamedPair extends Pair {
	public function new() {
		super("z");
	}
}

class Square extends Shape {
	public function new() {
		super();
	}
}

class Circle extends Shape {
	public function new(radius:Int) {
		super(radius);
	}
}

class Main {
	static function main() {
		var shape = new Shape();
		Sys.println(shape.size);
		Sys.println(shape.name);
		Sys.println(shape.grow());
		Sys.println(shape.grow(5));
		Sys.println(shape.scale());
		Sys.println(shape.scale(2.0));
		Sys.println(shape.describe());
		Sys.println(shape.describe(5));
		Sys.println(shape.describe("p"));
		Sys.println(shape.describe("p", 7, false));
		Sys.println(Shape.make().size);
		Sys.println(Shape.make(3).size);
		var square = new Square();
		Sys.println(square.size);
		Sys.println(square.name);
		var circle = new Circle(4);
		Sys.println(circle.size);
		Sys.println(circle.name);
		Sys.println(circle.grow());

		// A Dynamic-typed constructor default through super().
		Sys.println(Std.string(new DefaultHolder().value));

		// Skipped leading and middle optional arguments with defaults (Haxe passes null for them).
		var pair = new Pair();
		Sys.println(Pair.joinStatic("x"));
		Sys.println(pair.join("x"));
		Sys.println(new Pair("y").n);
		var named = new NamedPair();
		Sys.println(named.n);
		Sys.println(named.s);
		Sys.println(pair.lead("a", 1.5));
	}
}
