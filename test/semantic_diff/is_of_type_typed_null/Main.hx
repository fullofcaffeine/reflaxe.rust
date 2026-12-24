/**
	`Std.isOfType` on a statically typed value that is null is false (haxe_rust-nys8). The compiler may
	answer true at compile time only for a value that cannot be null; a reference that can be null is
	checked when the program runs.
**/
interface Shape {
	function area():Int;
}

class Base implements Shape {
	public function new() {}

	public function area():Int {
		return 1;
	}
}

class Mid extends Base {
	public function selfIs():String {
		return Std.isOfType(this, Mid) + " " + Std.isOfType(this, Shape) + " " + Std.isOfType(this, Leaf);
	}
}

class Tip extends Mid {}

class Leaf {
	public function new() {}
}

enum Color {
	Red;
	Blue(level:Int);
}

class Main {
	static var calls = 0;

	static function counted():Int {
		calls++;
		return calls;
	}

	static function report(label:String, value:Bool):Void {
		Sys.println(label + " " + value);
	}

	static function reportPair(label:String, first:Bool, second:Bool):Void {
		Sys.println(label + " " + first + " " + second);
	}

	static function main():Void {
		var leaf:Null<Leaf> = null;
		var mid:Null<Mid> = null;
		var base:Null<Base> = null;
		var shape:Null<Shape> = null;
		var items:Array<Int> = null;
		var text:String = null;
		var color:Null<Color> = null;
		report("leaf", Std.isOfType(leaf, Leaf));
		report("mid-as-base", Std.isOfType(mid, Base));
		report("mid-as-shape", Std.isOfType(mid, Shape));
		report("base", Std.isOfType(base, Base));
		report("base-as-mid", Std.isOfType(base, Mid));
		report("shape", Std.isOfType(shape, Shape));
		report("shape-as-base", Std.isOfType(shape, Base));
		report("items", Std.isOfType(items, Array));
		report("text", Std.isOfType(text, String));
		report("color", Std.isOfType(color, Color));

		leaf = new Leaf();
		mid = new Mid();
		base = new Mid();
		shape = new Base();
		items = [1];
		text = "t";
		color = Blue(2);
		report("leaf", Std.isOfType(leaf, Leaf));
		report("mid-as-base", Std.isOfType(mid, Base));
		report("mid-as-shape", Std.isOfType(mid, Shape));
		report("base", Std.isOfType(base, Base));
		report("base-as-mid", Std.isOfType(base, Mid));
		report("shape", Std.isOfType(shape, Shape));
		report("shape-as-base", Std.isOfType(shape, Base));
		report("items", Std.isOfType(items, Array));
		report("text", Std.isOfType(text, String));
		report("color", Std.isOfType(color, Color));
		var plain = new Leaf();
		report("plain", Std.isOfType(plain, Leaf));

		var count = 5;
		var maybeCount:Null<Int> = null;
		var flag = true;
		var ratio = 1.5;
		report("int", Std.isOfType(count, Int));
		report("int-as-float", Std.isOfType(count, Float));
		report("null-int", Std.isOfType(maybeCount, Int));
		report("bool", Std.isOfType(flag, Bool));
		report("float", Std.isOfType(ratio, Float));
		report("float-as-int", Std.isOfType(ratio, Int));
		maybeCount = 3;
		report("some-int", Std.isOfType(maybeCount, Int));

		var assigned:Null<Leaf> = null;
		var assignedCount:Null<Int> = null;
		report("assign-leaf", Std.isOfType(assigned = new Leaf(), Leaf));
		report("assign-int", Std.isOfType(assignedCount = 5, Int));
		report("assigned", assigned != null && assignedCount == 5);

		var whole = 2.0;
		var maybeWhole:Null<Float> = 4.0;
		var noWhole:Null<Float> = null;
		report("whole-as-int", Std.isOfType(whole, Int));
		report("half-as-int", Std.isOfType(ratio, Int));
		reportPair("null-float-as-int", Std.isOfType(maybeWhole, Int), Std.isOfType(noWhole, Int));
		var dynInt:Dynamic = 5; // dynamic-usage-guard: allow Std.isOfType on a Dynamic Int
		var dynWhole:Dynamic = 6.0; // dynamic-usage-guard: allow Std.isOfType on a Dynamic whole Float
		report("dyn-int-as-float", Std.isOfType(dynInt, Float));
		report("dyn-whole-as-int", Std.isOfType(dynWhole, Int));

		var tip:Null<Tip> = new Tip();
		var noTip:Null<Tip> = null;
		reportPair("tip-as-base-is-mid", Std.isOfType((tip : Base), Mid), Std.isOfType((noTip : Base), Mid));
		reportPair("new", Std.isOfType(new Leaf(), Leaf), Std.isOfType(new Leaf(), Base));
		Sys.println((new Mid()).selfIs());
		report("evaluated", Std.isOfType(counted(), Bool) || Std.isOfType(counted(), Int));
		Sys.println("calls " + calls);
	}
}
