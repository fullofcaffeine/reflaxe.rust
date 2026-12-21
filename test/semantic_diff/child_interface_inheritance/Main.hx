/**
	A value typed as a child interface (haxe_rust-uqt7): it calls the methods it inherits from its parent
	interfaces, and it converts to a parent interface as a call argument, a nullable value, a return value,
	an array element, and in assignments to a parent-typed local or field. Covers two parents, a chain of
	three interfaces, a generic child of a plain parent, a plain child of a generic parent, and a class
	with subclasses behind the child.
**/
interface Named {
	function name():String;
}

interface Sized {
	function size():Int;
}

interface Shown extends Named extends Sized {
	function show():String;
}

interface Framed extends Shown {
	function frame():String;
}

interface Holder<T> extends Sized {
	function first():T;
}

interface Box<T> {
	function get():T;
	function put(value:T):Void;
}

interface IntBox extends Box<Int> {
	function twice():Int;
}

class Cell implements IntBox {
	var value:Int;

	public function new(value:Int) {
		this.value = value;
	}

	public function get():Int {
		return value;
	}

	public function put(value:Int):Void {
		this.value = value;
	}

	public function twice():Int {
		return value * 2;
	}
}

interface Valued {
	function getValue():Int;
}

interface Renamed extends Valued {
	function get_value():Int;
}

class Both implements Renamed {
	public function new() {}

	public function getValue():Int {
		return 1;
	}

	public function get_value():Int {
		return 2;
	}
}

class Plain implements Framed {
	public function new() {}

	public function name():String {
		return "plain";
	}

	public function size():Int {
		return 5;
	}

	public function show():String {
		return "<" + name() + ">";
	}

	public function frame():String {
		return "[" + show() + "]";
	}
}

class Base implements Shown {
	public function new() {}

	public function name():String {
		return "base";
	}

	public function size():Int {
		return 1;
	}

	public function show():String {
		return "(" + name() + ")";
	}
}

class Derived extends Base {
	override public function name():String {
		return "derived";
	}
}

class Ints implements Holder<Int> {
	var items:Array<Int>;

	public function new(items:Array<Int>) {
		this.items = items;
	}

	public function first():Int {
		return items[0];
	}

	public function size():Int {
		return items.length;
	}
}

class Keeper {
	public var named:Named;
	public var maybe:Null<Sized>;

	public function new(named:Named) {
		this.named = named;
	}
}

class Main {
	static function named(value:Named):String {
		return value.name();
	}

	static function measure(value:Sized):Int {
		return value.size();
	}

	static function maybeNamed(value:Null<Named>):String {
		return value == null ? "none" : value.name();
	}

	static function asNamed(value:Framed):Named {
		return value;
	}

	static function main():Void {
		var framed:Framed = new Plain();
		Sys.println(framed.name() + " " + framed.size() + " " + framed.show() + " " + framed.frame());
		Sys.println(named(framed) + " " + measure(framed) + " " + maybeNamed(framed) + " " + asNamed(framed).name());

		var shown:Shown = new Derived();
		Sys.println(shown.name() + " " + shown.size() + " " + named(shown) + " " + measure(shown));

		var nothing:Null<Shown> = null;
		var something:Null<Shown> = new Base();
		Sys.println(maybeNamed(nothing) + " " + maybeNamed(something));

		var shownList:Array<Shown> = [new Base(), new Derived()];
		Sys.println(named(shownList[1]) + " " + measure(shownList[0]));

		var local:Named = framed;
		var keeper = new Keeper(shown);
		keeper.maybe = framed;
		Sys.println(local.name() + " " + keeper.named.name() + " " + keeper.maybe.size());
		keeper.named = framed;
		keeper.maybe = nothing;
		Sys.println(keeper.named.name() + " " + (keeper.maybe == null));

		var holder:Holder<Int> = new Ints([4, 5, 6]);
		Sys.println(holder.first() + " " + holder.size() + " " + measure(holder));

		var box:IntBox = new Cell(3);
		box.put(box.get() + 4);
		Sys.println(box.get() + " " + box.twice());

		// The inherited `getValue` and the own `get_value` have one Rust name: the inherited one stays
		// reachable through the parent.
		var renamed:Renamed = new Both();
		var valued:Valued = new Both();
		Sys.println(renamed.get_value() + " " + valued.getValue());

		var mid:Base = new Derived();
		var viaClass:Shown = mid;
		Sys.println(viaClass.name() + " " + named(viaClass));
	}
}
