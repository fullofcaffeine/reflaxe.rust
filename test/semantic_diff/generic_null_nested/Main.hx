// A generic member declared `Null<T>` where `T` is itself `Null<Int>`, called from an open class, and as a value.
class Cell<T> {
	public var item:Null<T>;
	public var prop(get, set):Null<T>;

	var raw:Null<T>;

	public function new() {}

	function get_prop():Null<T> return raw;

	function set_prop(v:Null<T>):Null<T> return raw = v;

	public function put(x:Null<T>):Void item = x;

	public function has():Bool return item != null;

	public function or(d:Null<T>):Null<T> return item == null ? d : item;

	public function viaStatic(d:Null<T>):Null<T> return Main.orElse(item, d);
}

class Leaf extends Cell<Null<Float>> {
	public function new() super();
}

class Words extends Cell<String> {
	public function new() super();
}

class Main {
	public static function orElse<T>(v:Null<T>, d:Null<T>):Null<T> return v == null ? d : v;

	static function useProp(cell:Cell<Null<Float>>) {
		cell.prop = 2;
		Sys.println(cell.prop + 1);
		cell.prop = null;
		Sys.println(cell.prop == null);
	}

	static function maybe(n:Int):Null<Int> return n > 0 ? n : null;

	static function main() {
		var c = new Cell<Null<Int>>();
		c.put(5);
		Sys.println(c.has() + " " + c.or(1) + " " + c.viaStatic(2));
		c.put(null);
		Sys.println(c.has() + " " + c.or(1) + " " + c.viaStatic(2) + " " + c.or(null));
		c.put(maybe(7));
		Sys.println(c.item);
		c.put(maybe(0));
		Sys.println(c.has());
		c.item = 3;
		Sys.println(c.or(maybe(0)));
		useProp(new Leaf());
		useProp(new Cell<Null<Float>>());

		var text = new Cell<String>();
		Sys.println(text.viaStatic("z"));
		var ints = new Cell<Int>();
		Sys.println(ints.viaStatic(null));

		var put = text.put;
		put("a");
		Sys.println(text.has() + " " + text.item);
		var none:Null<String> = null;
		put(none);
		Sys.println(text.has());
		var or = ints.or;
		Sys.println(or(4));
		Sys.println(or(null) == null);
		var wordOr = new Words().or;
		Sys.println(wordOr("w"));
		Sys.println(wordOr(null) == null);
	}
}
