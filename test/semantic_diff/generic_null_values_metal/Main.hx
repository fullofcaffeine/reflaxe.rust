// One null: `Null<T>` in generic code is null also when `T` is itself nullable, an object or a String.
class Cell<T> {
	var value:Null<T> = null;
	public function new() {}
	public function set(next:T):Bool { if (value == next) return false; value = next; return true; }
	public function has():Bool return value != null;
	public function get(other:T):T { var v = value; return v == null ? other : v; }
}
class Item { public var n:Int; public function new(n) this.n = n; }
enum Shape { Dot; Box(size:Int); }
enum Held<T> { Empty; Full(v:T); }
class Main {
	static function isNull<T>(a:Null<T>):Bool return a == null;
	static function first<T>(a:Array<T>):Null<T> return a.length > 0 ? a[0] : null;
	static function firstOr<T>(a:Array<T>, other:T):T { var x = first(a); return if (x != null) x else other; }
	static function same<T>(a:Null<T>, b:Null<T>):Bool return a == b;
	static function differ<T>(a:T, b:Null<T>):Bool return a != b;
	static function through<T>(a:Array<T>):Bool return isNull(first(a));
	static function main() {
		var c = new Cell<Null<Int>>();
		Sys.println([c.set(null), c.has(), c.set(2), c.has(), c.set(2), c.set(null), c.has()]);
		var s = new Cell<Null<String>>();
		var none:Null<String> = null;
		Sys.println([s.set(none), s.has(), s.set("a"), s.has(), s.set("a")]);
		s.set(none); Sys.println(s.get("other"));
		var i = new Cell<Item>();
		var it = new Item(1);
		Sys.println([i.set(null), i.has(), i.set(it), i.has(), i.set(it), i.set(new Item(1))]);
		var f = new Cell<Int->Int>();
		Sys.println(f.has()); f.set(x -> x); Sys.println(f.has());
		var a = new Cell<Array<Int>>(); a.set(null); Sys.println(a.has()); a.set([]); Sys.println(a.has());
		var e = new Cell<Shape>(); Sys.println(e.has()); e.set(Dot); Sys.println(e.has());
		var h = new Cell<Held<String>>(); h.set(Full("x")); Sys.println(h.has());
		var d = new Cell<Dynamic>(); d.set(null); Sys.println(d.has()); d.set(1); Sys.println(d.has()); // dynamic-usage-guard: allow the test gives an untyped value to a generic class
		var n = new Cell<Int>(); Sys.println(n.has()); n.set(0); Sys.println(n.has());
		var nulls:Array<Null<Int>> = [null, 3];
		Sys.println([isNull(first(nulls)), through(nulls), through([1]), through([none]), through([it])]);
		Sys.println(firstOr(nulls, 7)); Sys.println(firstOr([none], "b"));
		Sys.println([same(none, null), same("a", none), same("a", "a"), differ("a", none), differ(none, null), differ(1, 1)]);
	}
}
