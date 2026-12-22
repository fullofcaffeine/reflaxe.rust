/**
	A value of a type parameter `T` turned into text (haxe_rust-oala): string concatenation on either
	side, `Std.string`, string interpolation, `Array.join` and `Array.toString`, in generic classes,
	functions and closures, for scalars, strings, objects, enums, arrays, and enums and arrays that hold
	a `T`. Functions with their own Rust bounds keep the text those bounds give.
**/
class Point {
	public var x:Int;
	public var y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}

	public function toString():String {
		return "(" + x + "," + y + ")";
	}
}

enum Color {
	Red;
	Rgb(r:Int, g:Int, b:Int);
}

enum Wrap<T> {
	W(v:T);
}

class Holder<T> {
	var value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function show():String {
		return "value=" + value;
	}

	public function after():String {
		return value + "!";
	}

	public function viaStd():String {
		return Std.string(value);
	}

	public function interpolated():String {
		return 'held $value';
	}

	public function append(prefix:String):String {
		var text = prefix;
		text += value;
		return text;
	}
}

interface Named<T> {
	function toString():String;
}

class Tag<T> implements Named<T> {
	final value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function toString():String {
		return "#" + value;
	}
}

class Labelled<T> {
	public final label:String;

	public function new(label:String) {
		this.label = label;
	}
}

class Kid<T> extends Labelled<T> {
	public function new(value:T) {
		super("kid " + value);
	}
}

class NullableHolder extends Holder<Null<Int>> {
	public function new(value:Null<Int>) {
		super(value);
	}
}

class StringKid extends Kid<String> {
	public function new() {
		super("s");
	}
}

class IntKid extends Kid<Int> {
	public function new() {
		super(7);
	}
}

class Main {
	static function describe<T>(value:T):String {
		return "<" + value + ">";
	}

	static function orNull<T>(value:Null<T>):String {
		return "or " + value;
	}

	static function twice<T>(value:T):String {
		var show = () -> "" + value;
		return show() + show() + value;
	}

	static function joined<T>(values:Array<T>):String {
		return values.join("|") + " " + values.toString();
	}

	static function inside<T>(value:T):String {
		return "in " + [value] + " " + W(value) + " " + [W(value)].join(";") + " " + [[value]].join(";");
	}

	@:rustGeneric("T: std::fmt::Display + Clone")
	static function display<T>(values:Array<T>):String {
		return values.join(",");
	}

	@:rustGeneric("T: std::fmt::Debug")
	static function debug<T>(value:T):String {
		return "debug " + value;
	}

	static function tags<T>(values:Array<Tag<T>>, named:Array<Named<T>>):String {
		return values.join(",") + " " + values.toString() + " " + named.join(",") + " " + [values].join(";");
	}

	static function line<T>(holder:Holder<T>):String {
		return holder.show() + " " + holder.after() + " " + holder.viaStd() + " " + holder.interpolated() + " " + holder.append("+");
	}

	static function main():Void {
		Sys.println(line(new Holder(7)));
		Sys.println(line(new Holder(2.5)));
		Sys.println(line(new Holder(true)));
		Sys.println(line(new Holder("s")));
		Sys.println(line(new Holder(new Point(1, 2))));
		Sys.println(line(new Holder(Rgb(1, 2, 3))));
		Sys.println(line(new Holder(Red)));
		Sys.println(line(new Holder([1, 2])));
		var nothing:Null<String> = null;
		Sys.println(line(new Holder(nothing)));
		Sys.println(describe(3) + describe("t") + describe(new Point(3, 4)) + describe(Red));
		Sys.println(orNull(4) + " " + orNull(2.5) + " " + orNull(true));
		Sys.println(twice(1) + " " + twice("w") + " " + twice(new Point(7, 8)) + " " + twice(Rgb(4, 5, 6)));
		Sys.println(joined([1, 2]) + " " + joined(["a", "b"]) + " " + joined([new Point(1, 1)]) + " " + joined([Red]) + " " + joined([[1], [2, 3]]));
		Sys.println(inside(1) + " " + inside("s"));
		Sys.println(tags([new Tag(1), new Tag(2)], [new Tag(3)]) + " " + tags([new Tag("a")], [new Tag("b")]));
		Sys.println(new NullableHolder(4).show() + " " + new NullableHolder(null).show() + " " + new NullableHolder(null).viaStd());
		Sys.println(new StringKid().label + ", " + new IntKid().label + ", " + new Kid(1.5).label);
		Sys.println(display([1, 2]) + " " + debug(5));
	}
}
