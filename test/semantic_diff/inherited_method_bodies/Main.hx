/**
	A method body that boxes a value (`"text" + count`) works in every copy Rust emits: in its own class,
	as an inherited method of each subclass, and as the target of `super.method(...)` (haxe_rust-tqub).
	Each copy used to stop the build with a missing saved Dynamic decision. A method called directly on
	`new Base()` when `Base` has subclasses used to miss its trait import. Value-struct methods and the
	specializations of a `@:generic` method (`wrap_Int`, `wrap_String`) keep working.
**/
class Base {
	public var size:Int;

	public function new(size:Int = 8) {
		this.size = size;
	}

	public function describe(?prefix:String, count:Int = 2):String {
		return (prefix == null ? "none" : prefix) + ":" + count + "/" + size;
	}

	public function labels(n:Int):Array<String> {
		var make = (i:Int) -> "item" + i + "@" + size;
		return [for (i in 0...n) make(i)];
	}

	public dynamic function badge():String {
		return "badge" + size;
	}
}

// Inherits every method unchanged.
class Child extends Base {
	public function new() {
		super(3);
	}
}

// Overrides `describe` and calls the parent's body.
class Middle extends Base {
	override public function describe(?prefix:String, count:Int = 2):String {
		return "[" + super.describe(prefix, count + 10) + "]";
	}
}

// Inherits Middle's override, which calls Base's body through `super`.
class Leaf extends Middle {
	public function new() {
		super(5);
	}

	override public function labels(n:Int):Array<String> {
		var parent = super.labels(n);
		parent.push("leaf" + n);
		return parent;
	}
}

class Holder<T> {
	public var count:Int = 1;
	public var items:Array<T> = [];

	public function new() {}

	public function add(value:T):String {
		items.push(value);
		return "count=" + count + " items=" + items.length;
	}
}

class IntHolder extends Holder<Int> {}

@:rustStruct final class Point {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}

	public function label(n:Int):String {
		return "p" + x + ":" + n;
	}
}

class Tool {
	public var count:Int = 2;

	public function new() {}

	@:generic public function wrap<T>(value:T):Array<T> {
		Sys.println("wrap" + count);
		return [value];
	}
}

class Main {
	static function main() {
		Sys.println(new Base().describe());
		Sys.println(new Child().describe("c", 5));
		Sys.println(new Middle().describe("m"));
		Sys.println(new Leaf().describe());

		var all:Array<Base> = [new Base(1), new Child(), new Middle(2), new Leaf()];
		for (item in all)
			Sys.println(item.describe("all") + " " + item.labels(2).join(",") + " " + item.badge());

		var child = new Child();
		child.badge = () -> "custom" + child.size;
		Sys.println(child.badge());

		Sys.println(new Point(4).label(9));
		var tool = new Tool();
		Sys.println(tool.wrap(1).length + tool.wrap("s").length);

		Sys.println(new Holder<String>().add("s"));
		Sys.println(new IntHolder().add(7));
	}
}
