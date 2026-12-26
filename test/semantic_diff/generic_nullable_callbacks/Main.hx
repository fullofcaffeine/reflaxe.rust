class P { public var n:Int; public function new(n:Int) this.n = n; public function toString() return "P" + n; }
class Main {
	static function maps<U, V>(a:Array<Null<U>>, f:Null<U>->V):Array<V> return a.map(f);
	static function fs<U>(d:U):Array<Null<U>->U> return [x -> x == null ? d : x, function(x) { if (x != null) return x; return d; }];
	static function opt<U>(f:?U->String, x:Null<U>):String return f() + f(x);
	static function find<U>(a:Array<U>, f:U->Bool):Null<U> { for (x in a) if (f(x)) return x; return null; }
	static function finder<U>(a:Array<U>):(U->Bool)->Null<U> return f -> find(a, f);
	static function late<U>(xs:Array<Null<U>>):Void->Null<U> { var i = 0; return () -> xs[i++]; }
	static function sorted<U>(a:Array<Null<U>>, c:Null<U>->Null<U>->Int):Array<Null<U>> { var b = a.copy(); b.sort(c); return b; }
	static function keep<U>(a:Array<Null<U>>):Array<Null<U>> return a.filter(x -> x != null);
	static function main() {
		Sys.println(maps(["a", null], s -> s == null ? "-" : s + "!")); Sys.println(maps([1, null], i -> i == null)); Sys.println(maps([new P(1), null], p -> p == null ? 0 : p.n));
		for (f in fs("d")) Sys.println(f(null) + f("x")); for (f in fs(1)) Sys.println(f(null) + f(4)); for (f in fs(new P(0))) Sys.println(f(null).n + f(new P(4)).n);
		Sys.println(opt((?s:String) -> "" + s, "q")); Sys.println(opt((?s:Int) -> "" + s, 3));
		Sys.println(finder(["ab", "c"])(s -> s.length == 1)); Sys.println(finder(["ab"])(s -> false)); Sys.println(finder([1, 2])(s -> s > 1)); Sys.println(finder([1])(s -> s > 1));
		var l = late(["a", null, "b"]); Sys.println(l() + l() + l() + l()); var k = late([1, null]); Sys.println(k()); Sys.println(k());
		Sys.println(sorted(["b", null, "a"], (x, y) -> x == null ? -1 : y == null ? 1 : Reflect.compare(x, y))); Sys.println(keep(["b", null]).length + keep([null, 1, 2]).length);
	}
}
