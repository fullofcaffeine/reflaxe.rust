/**
	A value of a type parameter stored in Dynamic or in a record (haxe_rust-foaf, haxe_rust-4qig).
	The boxed value must behave as if its concrete type had been boxed: numbers add, null references
	are null, objects keep identity, class and `toString`, and enum values keep text and equality.
**/
enum Wrap<T> {
	W(v:T);
	Empty;
}

class Plain {
	public function new() {}
}

class Base {
	public function new() {}

	public function toString():String {
		return "base";
	}
}

class Kid extends Base {
	override public function toString():String {
		return "kid";
	}
}

/** Boxes its own type parameter in a method, and a method's type parameter next to it. **/
class Cell<T> {
	var value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function boxed():Dynamic { // dynamic-usage-guard: allow this test boxes a class type parameter
		return value;
	}

	public function beside<U>(other:U):{own:T, other:U} {
		return {own: value, other: other};
	}
}

class Holder<T> {
	final value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function boxed():Dynamic { // dynamic-usage-guard: allow this test boxes a class type parameter
		return value;
	}
}

/** The inherited `boxed` converts an `Int`. **/
class IntHolder extends Holder<Int> {
	public function new() {
		super(7);
	}
}

class Main {
	static function box<T>(v:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return v;
	}

	static function through<T>(v:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return box(v);
	}

	static function boxWrap<T>(w:Wrap<T>):Dynamic { // dynamic-usage-guard: allow this test boxes a generic enum
		return w;
	}

	/** The enum value and the class instance reach `box` with this function's `T` inside. **/
	static function throughWrap<T>(v:T):Dynamic { // dynamic-usage-guard: allow this test boxes a generic enum in another generic function
		return box(W(v));
	}

	static function throughCell<T>(v:T):Dynamic { // dynamic-usage-guard: allow this test boxes a generic class in another generic function
		return box(new Cell(v));
	}

	static function record<T>(v:T):{v:T} {
		return {v: v};
	}

	static function main():Void {
		var number:Int = box(1);
		var text:String = box("a");
		Sys.println("values " + (number + 1) + " " + text + "b");
		var noInt:Null<Int> = null;
		var noPlain:Plain = null;
		Sys.println("nulls " + (box(noInt) == null) + " " + (box(noPlain) == null));
		var plain = new Plain();
		Sys.println("identity " + (box(plain) == box(plain)) + " " + (through(plain) == box(plain)) + " " + (box(plain) == box(new Plain())));
		var kid:Base = new Kid();
		Sys.println("class " + Std.isOfType(box(kid), Kid) + " " + Std.string(through(kid)));
		// A typed `Empty`: with no other use, the compiler asks for the type argument of `boxWrap(Empty)`.
		var none:Wrap<Int> = Empty;
		Sys.println("enum " + Std.string(boxWrap(W(1))) + " " + (boxWrap(none) == boxWrap(none)));
		Sys.println("record " + record(1).v + " " + record("s").v + " " + (record(plain).v == plain));
		var cell:Cell<String> = throughCell("in");
		var inCell:String = cell.boxed();
		var seven:Int = new IntHolder().boxed();
		Sys.println("class parameter " + inCell + " " + (seven + 1) + " " + cell.beside(2).own + cell.beside(2).other);
		Sys.println("second level " + Std.string(throughWrap(3)) + " " + Std.string(throughWrap("w")));
		var noText:String = null;
		var maybeText:Null<String> = "maybe";
		Sys.println("null text " + (box(noText) == null) + " " + Std.string(box(maybeText)) + " " + (record(noText).v == null) + " "
			+ Std.string(throughWrap(noText)));
	}
}
