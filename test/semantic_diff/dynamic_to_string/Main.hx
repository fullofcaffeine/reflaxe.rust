/**
	Values that reach the runtime as Dynamic print Haxe's text, not a Rust type marker (haxe_rust-f3dc).

	Before this fixture, `Sys.println(obj)`, `Sys.print(obj)`, `Std.string(d)` with a Dynamic `d`, and
	`"c:" + d` printed `<Dynamic:hxrt::cell::HxRef<...>>`. Haxe calls the object's `toString` at run time,
	or prints the class path when the class has none.

	Covered: a class with `toString` (own, inherited, private, generic), a `toString` that only a subclass
	declares while the static type is the parent, an override through a base-typed value, interface-typed
	values (with and without `toString` on the interface), classes without `toString` (top-level, packaged,
	module-private, generic), null instances (a plain class, a nullable base class, a nullable interface),
	`Array<Dynamic>`, an anonymous object, and `StringBuf.add`. Typed arrays (`Std.string(items)`, `join`)
	and enum values are later slices.
**/
class Solo {
	public var n:Int;

	public function new(n:Int) {
		this.n = n;
	}

	public function toString():String {
		return "Solo(" + n + ")";
	}
}

class Inherits extends Solo {}

class Plain {
	public function new() {}
}

class Tag {
	public function new() {}

	public function toString():String {
		return "Tag";
	}
}

class Base {
	public function new() {}
}

class Kid extends Base {
	public function new() {
		super();
	}

	public function toString():String {
		return "Kid!";
	}
}

class PBase {
	public function new() {}

	public function toString():String {
		return "PBase";
	}
}

class PKid extends PBase {
	public function new() {
		super();
	}

	override public function toString():String {
		return "PKid";
	}
}

interface Named {
	function toString():String;
}

class N implements Named {
	public function new() {}

	public function toString():String {
		return "N!";
	}
}

interface Shape {}

class Square implements Shape {
	public function new() {}

	public function toString():String {
		return "Square";
	}
}

class Holder<T> {
	public var value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function toString():String {
		return "Holder";
	}
}

class Bare<T> {
	public var value:T;

	public function new(value:T) {
		this.value = value;
	}
}

class Priv {
	public function new() {}

	function toString():String {
		return "priv";
	}
}

private class Hidden {
	public function new() {}
}

// A toString that changes the array holding it.
class Grower {
	var owner:Array<Dynamic>; // dynamic-usage-guard: allow fixture for printing an object that changes its Dynamic array

	public function new(owner:Array<Dynamic>) { // dynamic-usage-guard: allow fixture for printing an object that changes its Dynamic array
		this.owner = owner;
	}

	public function toString():String {
		owner.push(0);
		return "len=" + owner.length;
	}
}

class Main {
	static function main() {
		var s = new Solo(1);
		Sys.println(s);
		Sys.print(s);
		Sys.print("\n");

		var d:Dynamic = s; // dynamic-usage-guard: allow fixture boxes a class instance into Dynamic
		Sys.println(Std.string(d));
		Sys.println("c:" + d);
		var inherited:Dynamic = new Inherits(2); // dynamic-usage-guard: allow fixture boxes an inherited toString
		Sys.println(inherited);

		// The static type has no toString; the run-time class does.
		var b:Base = new Kid();
		Sys.println(b);
		Sys.println(Std.string(b));
		Sys.println("b:" + b);

		var pb:PBase = new PKid();
		Sys.println(pb);
		var named:Named = new N();
		Sys.println(named);
		var shape:Shape = new Square();
		Sys.println(shape);

		Sys.println(new Plain());
		Sys.println(Std.string(new pack.Thing()));
		Sys.println(new Hidden());
		Sys.println(new Bare<Int>(1));
		var generic:Dynamic = new Holder<String>("g"); // dynamic-usage-guard: allow fixture boxes a generic class instance
		Sys.println(generic);
		var hidden:Dynamic = new Priv(); // dynamic-usage-guard: allow fixture boxes a class whose toString is private
		Sys.println(hidden);

		var none:Tag = null;
		Sys.println(none);
		Sys.println("none:" + Std.string((none : Dynamic))); // dynamic-usage-guard: allow fixture boxes a null instance
		// Nullable base-class and interface values are trait objects; a null one boxes as Dynamic null.
		var noBase:Null<Base> = null;
		var noName:Null<Named> = null;
		var someBase:Null<Base> = new Kid();
		Sys.println(noBase);
		Sys.println(noName);
		Sys.println(someBase);

		var values:Array<Dynamic> = [s, 1, "x", 1.5, true, null]; // dynamic-usage-guard: allow fixture prints a mixed Dynamic array
		Sys.println(Std.string(values));
		Sys.println(values);
		var nested:Array<Dynamic> = [[1, 2], b]; // dynamic-usage-guard: allow fixture nests an Int array and an object
		Sys.println(nested);

		var record:Dynamic = {a: s}; // dynamic-usage-guard: allow fixture prints an anonymous object through Dynamic
		Sys.println(Std.string(record));
		var typedRecord = {a: s};
		Sys.println(typedRecord);

		var buf = new StringBuf();
		buf.add(s);
		buf.add(" ");
		buf.add(b);
		Sys.println(buf.toString());

		// Formatting an element whose toString changes the same array does not wait for the array's lock.
		var grows:Array<Dynamic> = []; // dynamic-usage-guard: allow fixture for printing an object that changes its Dynamic array
		grows.push(new Grower(grows));
		Sys.println(grows.join(","));
	}
}
