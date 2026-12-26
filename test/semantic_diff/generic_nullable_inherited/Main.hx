class Root<T> { public var xs:Array<Null<T>> = []; public function new() {} public function add(x:Null<T>) { xs.push(x); return this; } public function last():Null<T> return xs[xs.length - 1]; public function firstOr(d:T):T { for (x in xs) if (x != null) return x; return d; } }
class C extends Root<String> { public function joined():String return xs.join("/"); }
class N extends Root<Int> { public function sum():Int { var n = 0; for (x in xs) if (x != null) n += x; return n; } }
class R<T> { public function new() {} public function get():Null<T> return null; }
class K<U> extends R<U> { var a:Array<Null<U>> = []; public function put(x:U) { a.push(x); return this; } override function get():Null<U> return a[0]; }
class Main {
	static function show(r:R<String>):String return "" + r.get();
	static function main() {
		var c = new C(); c.xs.push(null); c.add("s").add(null); Sys.println(c.xs.length + c.joined()); Sys.println(c.last()); Sys.println(c.firstOr("d"));
		var n = new N(); n.add(3).add(null).add(4); Sys.println(n.sum()); Sys.println(n.xs); Sys.println(n.firstOr(0));
		Sys.println(show(new R()) + show(new K<String>()) + show(new K<String>().put("k"))); Sys.println(new K<Int>().put(5).get());
		var r = new Root<Array<Int>>(); r.add([1]).add(null); Sys.println(r.firstOr([]) + " " + r.last());
	}
}
