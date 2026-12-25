class Root<T> {
	public var item:Null<T>;
	public function new() {}
	public function take(v:Null<T>):Null<T> return v;
	public function keep(v:Null<T>):Bool { item = v; return item == null; }
}
class Leaf extends Root<String> {
	public function new() super();
	public function set(v:String):Void item = v;
	public function own(v:String):String { item = v; return take(item) + "!"; }
}
class Count extends Root<Int> { public function new() super(); }
class Pairs<K> extends Root<Array<K>> { public function new() super(); }
class Main {
	static function main() {
		var l = new Leaf();
		l.item = "d"; Sys.println(l.item);
		Sys.println(l.take(null)); Sys.println(l.take("x"));
		Sys.println(l.keep(null) + " " + l.keep("k") + " " + l.item);
		Sys.println(l.own("mine"));
		l.item = null; Sys.println(l.item == null);
		var c = new Count();
		c.item = 3; Sys.println(c.item + 1); Sys.println(c.take(null)); Sys.println(c.keep(4) + " " + c.item);
		var p = new Pairs<Int>();
		p.item = [1, 2]; Sys.println(p.item.length); Sys.println(p.take(null) == null); Sys.println(p.take([5])[0]);
		var f = l.take; Sys.println(f("bound")); Sys.println(f(null) == null);
	}
}
