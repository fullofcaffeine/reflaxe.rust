interface Named {
	function label():String;
}

interface Titled extends Named {
	function title():String;
}

class Base {
	public var id:Int;

	public function new(id:Int)
		this.id = id;

	public function kind():String
		return "base" + id;
}

class Sub extends Base implements Titled {
	public function subOnly():String
		return "sub" + id;

	override public function kind():String
		return "kind of " + subOnly();

	public function label():String
		return "label" + id;

	public function title():String
		return "title" + id;
}

class Leaf extends Sub {}

class Alone {
	public var n:Int;

	public function new(n:Int)
		this.n = n;
}

class AloneChild extends Alone {}

/** The program converts to this class only through the abstract. **/
abstract Wrapped(Alone) from Alone {
	public function show():String
		return "wrapped" + this.n;
}

class Other {
	public function new() {}
}

class Cell<T> {
	public var value:T;

	public function new(value:T)
		this.value = value;

	public function get():T
		return value;
}

class IntCell extends Cell<Int> {}

class Keyed<K> extends Cell<String> {
	public var key:K;

	public function new(key:K, value:String) {
		super(value);
		this.key = key;
	}
}

/** Class instances that go through untyped values and come back as another class or interface (haxe_rust-j36d). **/
class Main {
	static function named(value:Named):String
		return value.label();

	static function fits(value:Dynamic):Bool { // dynamic-usage-guard: allow the test converts untyped values to classes
		return try {
			var base:Base = value;
			base.kind() != "";
		} catch (e:haxe.Exception) {
			false;
		}
	}

	static function main():Void {
		var base:Base = new Sub(1);
		var fromBase:Dynamic = base; // dynamic-usage-guard: allow the test converts untyped values to classes
		var sub:Sub = cast fromBase;
		Sys.println(sub.subOnly());
		var again:Base = fromBase;
		Sys.println(again.kind());
		Sys.println(again == base);

		var fromSub:Dynamic = new Leaf(2); // dynamic-usage-guard: allow the test converts untyped values to classes
		var asBase:Base = fromSub;
		var maybeBase:Null<Base> = fromSub;
		Sys.println(asBase.kind() + maybeBase.kind());
		Sys.println(asBase == maybeBase);

		var asNamed:Named = fromSub;
		Sys.println(asNamed.label());
		var titled:Titled = sub;
		var fromTitled:Dynamic = titled; // dynamic-usage-guard: allow the test converts untyped values to classes
		var parent:Named = fromTitled;
		Sys.println(parent.label());
		var backToSub:Sub = fromTitled;
		Sys.println(backToSub.subOnly());
		Sys.println(named(fromTitled));
		Sys.println(named((fromSub : Sub)));

		var nullable:Null<Base> = new Sub(3);
		var fromNullable:Dynamic = nullable; // dynamic-usage-guard: allow the test converts untyped values to classes
		var required:Base = fromNullable;
		Sys.println(required.kind());
		Sys.println((cast fromNullable : Sub).subOnly());
		var nothing:Null<Base> = null;
		var fromNothing:Dynamic = nothing; // dynamic-usage-guard: allow the test converts untyped values to classes
		var stillNothing:Null<Base> = fromNothing;
		Sys.println(stillNothing == null);

		var fromCell:Dynamic = new IntCell(4); // dynamic-usage-guard: allow the test converts untyped values to classes
		var cell:Cell<Int> = fromCell;
		Sys.println(cell.get() + 1);
		var fromKeyed:Dynamic = new Keyed(1.5, "keyed"); // dynamic-usage-guard: allow the test converts untyped values to classes
		var texts:Cell<String> = fromKeyed;
		Sys.println(texts.get());

		var fromChild:Dynamic = new AloneChild(6); // dynamic-usage-guard: allow the test converts untyped values to classes
		var wrapped:Wrapped = fromChild;
		Sys.println(wrapped.show());

		Sys.println(fits(fromBase));
		Sys.println(fits(fromSub));
		Sys.println(fits(new Other()));
	}
}
