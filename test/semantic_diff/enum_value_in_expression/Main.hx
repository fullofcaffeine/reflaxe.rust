enum Two<T> { Pair(a:T, b:T); Rows(l:Array<Array<T>>); No; }
class P { public var n:Int; public function new(n) this.n = n; public function toString() return "P" + n; }
class Main { static function one<T>(x:T):String return "" + Pair([x], []); static function rows<T>(x:T):Int return Type.enumParameters(Rows([[x]])).length; static function wrap<T>(x:T):Array<Dynamic> // dynamic-usage-guard: allow the test reads untyped enum arguments
	return Type.enumParameters(Pair(Pair(x, x), No));
 static function main() { Sys.println(one(1)); Sys.println(one(new P(2))); Sys.println(rows("a")); Sys.println(wrap(1.5)); Sys.println(Type.enumParameters(Pair(new P(3), null))); Sys.println("" + Pair([new P(4)], [null])); Sys.println(Type.enumParameters(Pair({a: 1}, {a: 2})).length); Sys.println("" + No); var f = Pair; Sys.println(f(1, 2)); } }
