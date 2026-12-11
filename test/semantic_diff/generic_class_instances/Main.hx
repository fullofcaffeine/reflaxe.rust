/**
	Several `@:generic` class instances whose bodies box values to Dynamic (haxe_rust-2jbo). Haxe builds
	`GBox_Int` and `GBox_String` from one source body, so they share source positions, and each instance is
	a module of its own in the template's file. Each instance must find its own saved boxing decisions,
	including in a field initializer, a default argument, an inherited copy of a method in
	a subclass of an instance, and an instance of a generic class from another file.
**/
@:generic
class GBox<T> {
	public var v:T;
	public var n:Int = 1;
	public var label:String = "box" + 7;

	public function new(v:T) {
		this.v = v;
	}

	public function show(k:Int, suffix:String = "!"):String {
		return "g" + n + ":" + k + suffix + " " + label;
	}
}

class IntBox extends GBox<Int> {
	public function new() {
		super(40);
	}

	public function total():String {
		return "total " + (v + n);
	}
}

class Main {
	static function main():Void {
		Sys.println(new GBox<Int>(1).show(2));
		Sys.println(new GBox<String>("s").show(3, "?"));
		var sub = new IntBox();
		Sys.println(sub.show(5) + " " + sub.total());
		var pair = new Pair<Float>(1.5, 2.5);
		Sys.println(pair.text() + " " + new Pair<Bool>(true, false).text());
	}
}
