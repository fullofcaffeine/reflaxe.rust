class Main {
	static function group<T, K>(items:Array<T>, key:T->K, make:Void->Map<K, Int>):Map<K, Int> { var out = make(); for (i in items) { var k = key(i); out.set(k, (out.exists(k) ? out.get(k) : 0) + 1); } return out; }
	static function each<K>(m:Map<K, Int>, f:Map<K, Int>->Int):Int return f(m);
	static function made():Map<String, Int> return ["z" => 5];
	static function main() {
		var g = group(["a", "bb", "cc"], s -> s.length, () -> new Map()); Sys.println(g.get(2) + " " + g.exists(3));
		var h = group([1, 2, 3], n -> n % 2 == 0 ? "even" : "odd", () -> ["odd" => 10]); Sys.println(h["odd"]);
		Sys.println(group([1], n -> "z", made).get("z"));
		Sys.println(each(["q" => 3], m -> m["q"] + 1));
	}
}
