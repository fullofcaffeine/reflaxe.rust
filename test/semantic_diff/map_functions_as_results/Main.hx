class Holder<A, B> { public final change:Map<A, Int>->Map<B, Int>; public function new(c:Map<A, Int>->Map<B, Int>) { change = c; } }
class Main {
	static function ident<K>(f:Map<K, Int>->Map<K, Int>):Map<K, Int>->Map<K, Int> return f;
	
	static function main() { var g = ident((m:Map<String, Int>) -> { m.set("x", 9); return m; }); Sys.println(g(["a" => 1]).get("x")); var h = ident((m:Map<Int, Int>) -> m); Sys.println(h([2 => 7]).get(2)); Sys.println(new Holder((m:Map<String, Int>) -> { var k:Int = m.get("a"); [k => 4]; }).change(["a" => 8]).get(8)); }
}
