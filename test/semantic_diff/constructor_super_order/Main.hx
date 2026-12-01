/**
	A constructor's `super(...)` call runs the parent constructor chain at the call's position, after the
	class's own field initializers, as Haxe does (haxe_rust-nq94).

	Haxe places a class's field initializers before its `super(...)` call. The generated constructor used
	to skip a `super()` that was not the first statement (parent fields kept their zero values) and to
	stop the build for such a call with arguments. A `super(...)` argument passed to a `Dynamic` parameter
	also stopped the build, wherever the call was (haxe_rust-9w2j).
**/
class Trail {
	public static var steps:Array<String> = [];

	public static function note(step:String, value:Int):Int {
		steps.push(step);
		return value;
	}
}

class Base {
	public var n:Int = {
		var t = 3;
		Trail.note("Base.n", t * 2);
	};

	public function new() {
		Trail.note("Base.new", 0);
	}
}

// No constructor: Haxe generates one that runs `m`'s initializer, then `super()`.
class Child extends Base {
	public var m:Int = {
		var u = 2;
		Trail.note("Child.m", u + 1);
	};
}

class Root {
	public var label:String;
	public var size:Int;
	public var items:Array<Int> = [for (i in 0...3) i];

	public function new(label:String, size:Int = 7) {
		Trail.note("Root.new:" + size, 0);
		this.label = label;
		this.size = size;
	}
}

// An explicit constructor with statements before `super(...)`, and a local used after it.
class Middle extends Root {
	public var scale:Int = Trail.note("Middle.scale", 10);
	public var tag:String;

	public function new(base:Int) {
		var name = "mid" + base;
		var doubled = base * 2;
		super(name, doubled);
		Trail.note("Middle.new", 0);
		tag = name + "!";
		doubled += 1;
		size += doubled;
	}
}

// No constructor and a parent constructor with an argument: `super(base)` follows `extra`'s initializer.
class Leaf extends Middle {
	public var extra:Int = Trail.note("Leaf.extra", 5);
}

// `super()` after an initializer takes the parent's default argument.
class Defaulted extends Root {
	public var flag:Bool = Trail.note("Defaulted.flag", 1) == 1;

	public function new() {
		super("defaulted");
	}
}

// `super(...)` in each branch of an `if`.
class Branchy extends Root {
	public var k:Int = {
		var z = 4;
		z * z;
	};

	public function new(flag:Bool) {
		if (flag)
			super("yes")
		else
			super("no", 1);
		k += size;
	}
}

class Tagged {
	public var note:Dynamic; // dynamic-usage-guard: allow fixture for super(...) arguments boxed into a Dynamic parameter

	public function new(?note:Dynamic = "none") { // dynamic-usage-guard: allow fixture for super(...) arguments boxed into a Dynamic parameter
		this.note = note;
	}
}

// `super(...)` in several `switch` arms: values passed to a Dynamic parameter, and its default in two arms.
class Picked extends Tagged {
	public var pick:Int = Trail.note("Picked.pick", 3);

	public function new(choice:Int) {
		switch (choice) {
			case 0:
				super(42);
			case 1:
				super();
			case 2:
				super("text");
			default:
				super();
		}
	}
}

class Main {
	static function main() {
		var child = new Child();
		Sys.println("child " + child.n + " " + child.m);
		Sys.println(Trail.steps.join(","));

		Trail.steps = [];
		var middle = new Middle(4);
		Sys.println("middle " + middle.label + " " + middle.size + " " + middle.scale + " " + middle.tag + " " + middle.items.length);
		Sys.println(Trail.steps.join(","));

		Trail.steps = [];
		var leaf = new Leaf(1);
		Sys.println("leaf " + leaf.label + " " + leaf.size + " " + leaf.scale + " " + leaf.extra + " " + leaf.tag);
		Sys.println(Trail.steps.join(","));

		Trail.steps = [];
		var defaulted = new Defaulted();
		Sys.println("defaulted " + defaulted.label + " " + defaulted.size + " " + defaulted.flag);
		Sys.println(Trail.steps.join(","));

		var yes = new Branchy(true);
		var no = new Branchy(false);
		Sys.println("branches " + yes.label + " " + yes.k + " " + no.label + " " + no.k);

		for (choice in 0...4)
			Sys.println("picked " + choice + " " + new Picked(choice).note);

		var other = new Leaf(2);
		other.items.push(9);
		Sys.println("separate arrays " + leaf.items.length + " " + other.items.length);
	}
}
