/**
	A generic subclass that keeps its parent's type parameter (haxe_rust-krd8): the inherited field of
	type `T` must be built from the super constructor call, not from a placeholder that throws. Covers a
	two- and a three-level chain, a subclass that fixes `T` to a concrete type, a subclass with a second
	parameter, subclasses with field initializers (which Haxe puts before the super call), and fields of
	type `Array<T>` and `Null<T>` beside `T`.
**/
class Store<T> {
	public var value:T;
	public var history:Array<T>;
	public var previous:Null<T>;

	public function new(v:T) {
		value = v;
		history = [value];
		previous = null;
	}

	public function set(v:T):Void {
		previous = value;
		value = v;
		history.push(value);
	}

	public function describe():String {
		return "count=" + history.length + " hasPrevious=" + (previous != null);
	}
}

class Wrap<T> extends Store<T> {
	public function new(v:T) {
		super(v);
	}
}

class Labeled<T> extends Wrap<T> {
	public var label:String;

	public function new(label:String, v:T) {
		super(v);
		this.label = label;
	}

	override public function describe():String {
		return label + ": " + super.describe();
	}
}

class Counted<T> extends Store<T> {
	public var count:Int = 3;

	public function new(v:T) {
		super(v);
	}
}

class MiddleInit<T> extends Wrap<T> {
	public var tag:String = "mid";

	public function new(v:T) {
		super(v);
	}
}

class BelowInit<T> extends MiddleInit<T> {
	public function new(v:T) {
		super(v);
	}
}

class IntBox extends Store<Int> {
	public function new() {
		super(40);
	}

	public function bump():Int {
		set(value + 2);
		return value;
	}
}

class Pair<A, B> extends Store<A> {
	public var second:B;

	public function new(a:A, b:B) {
		super(a);
		second = b;
	}
}

class Twice<T> extends Pair<T, T> {
	public function new(v:T) {
		super(v, v);
	}
}

class Again<T> extends Store<T> {
	public var again:T;

	public function new(v:T) {
		super(v);
		again = v;
	}
}

class Main {
	static function main():Void {
		var wrap = new Wrap(5);
		wrap.set(6);
		Sys.println(wrap.describe() + " " + wrap.value + " " + wrap.previous);

		var labeled = new Labeled("name", "x");
		labeled.set("y");
		Sys.println(labeled.describe() + " " + labeled.value + " " + labeled.history.join(","));

		var ints = new IntBox();
		Sys.println(ints.bump() + " " + ints.describe());

		var pair = new Pair(1.5, true);
		Sys.println(pair.value + " " + pair.second + " " + pair.describe() + " " + pair.previous);

		var counted = new Counted("c");
		var below = new BelowInit(8);
		Sys.println(counted.value + " " + counted.count + " " + below.value + " " + below.tag + " " + below.describe());

		var twice = new Twice([1, 2]);
		var again = new Again(["q"]);
		twice.value.push(3);
		Sys.println(twice.value.join(",") + " " + twice.second.join(",") + " " + again.value.join(",") + " " + again.again.join(","));

		var asBox:Store<Int> = new Wrap(9);
		Sys.println(asBox.value + " " + asBox.describe());
	}
}
