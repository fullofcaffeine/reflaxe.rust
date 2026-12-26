class Err<T> { public var info:T; public function new(info:T, ?more:T) { this.info = more == null ? info : more; } public function set(v:T) info = v; }
class Pair<A, B> { public var a:A; public var b:B; public function new(a:A, b:B) { this.a = a; this.b = b; } }
enum Mode { Fast; Slow(n:Int); }
class Main {
	static function main() {
		var e = new Err<Dynamic>(3); // dynamic-usage-guard: allow the test gives typed values to an untyped type argument
		Sys.println(e.info + 1);
		var s = "v";
		for (value in [new Err<Any>("lit"), new Err<Any>(s + "w"), new Err<Any>(s), new Err<Any>(2.5), new Err<Any>(true), new Err<Any>([1, 2]), new Err<Any>(Slow(2)), new Err<Any>(null), new Err<Any>(1, "more")])
			Sys.println(value.info);
		Sys.println(s);
		e.set("set"); Sys.println(e.info); e.info = "z"; Sys.println(e.info);
		var p = new Pair<Int, Any>(1, "b"); Sys.println(p.a + " " + p.b);
	}
}
