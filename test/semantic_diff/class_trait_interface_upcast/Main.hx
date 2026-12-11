/**
	A value typed as a class with subclasses, used as an interface that the class or an ancestor
	implements (haxe_rust-yptp). Such a value is a class trait object (`dyn MidTrait`) and must convert
	to the interface's trait object: as a call argument, a nullable value, an array element, a return
	value, and in assignments to an interface-typed local or field.
**/
interface Named {
	function name():String;
}

interface Shown extends Named {
	function show():String;
}

class Root implements Shown {
	public function new() {}

	public function name():String {
		return "root";
	}

	public function show():String {
		return "<" + name() + ">";
	}
}

class Mid extends Root {
	override public function name():String {
		return "mid";
	}
}

class Leaf extends Mid {
	override public function name():String {
		return "leaf";
	}
}

interface Sized {
	function size():Int;
}

class Holder<T> implements Sized {
	public var items:Array<T>;

	public function new(items:Array<T>) {
		this.items = items;
	}

	public function size():Int {
		return items.length;
	}
}

class Pair<T> extends Holder<T> {}

class Keeper {
	public var shown:Shown;
	public var maybe:Null<Named>;

	public function new(shown:Shown) {
		this.shown = shown;
	}
}

class Main {
	static function show(value:Shown):String {
		return value.show();
	}

	static function named(value:Named):String {
		return value.name();
	}

	static function maybeNamed(value:Null<Named>):String {
		return value == null ? "none" : value.name();
	}

	static function asShown(value:Mid):Shown {
		return value;
	}

	static function measure(value:Sized):Int {
		return value.size();
	}

	static function main():Void {
		var mid:Mid = new Leaf();
		var root:Root = new Mid();
		Sys.println(show(mid) + " " + named(mid) + " " + named(root) + " " + maybeNamed(mid));

		var nothing:Null<Mid> = null;
		var something:Null<Mid> = new Mid();
		Sys.println(maybeNamed(nothing) + " " + maybeNamed(something));

		var mids:Array<Mid> = [new Mid(), new Leaf()];
		Sys.println(named(mids[0]) + " " + show(mids[1]));

		Sys.println(asShown(mid).show());

		var local:Named = mid;
		local = root;
		var keeper = new Keeper(mid);
		keeper.maybe = mid;
		Sys.println(local.name() + " " + keeper.shown.show() + " " + maybeNamed(keeper.maybe));
		keeper.shown = root;
		keeper.maybe = nothing;
		Sys.println(keeper.shown.show() + " " + maybeNamed(keeper.maybe));

		var holder:Holder<Int> = new Pair([1, 2, 3]);
		Sys.println(measure(holder));
		Sys.println(named(mid) + " " + mid.name());

		// Boxed from a Mid-typed value; a concrete boxed instance needs haxe_rust-j36d.
		var asMid:Mid = new Leaf();
		var boxed:Dynamic = asMid; // dynamic-usage-guard: allow a Dynamic value cast back to a class with subclasses
		Sys.println(named((boxed : Mid)) + " " + show(cast(boxed, Mid)));
	}
}
