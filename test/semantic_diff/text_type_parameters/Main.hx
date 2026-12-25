enum abstract Kind(String) to String { var Red = "red"; var Blue = "blue"; }
class Index<K:String, V> {
	final values = new Map<String, V>();
	final names:Array<K> = [];
	public function new() {}
	public function add(k:K, v:V) { if (!values.exists(k)) names.push(k); values[k] = v; return this; }
	public function get(k:K):Null<V> return values[k];
	public function keys():Array<K> return names;
	public function describe() return [for (n in names) '$n(${n.length})=${values[n]}'].join(" ");
}
class Main {
	static function rank<K:String>(k:K):Int return switch k { case "red": 1; case "blue": 2; case _: 0; }
	static function smaller<K:String>(a:K, b:K):K return a < b ? a : b;
	static function same<K:String>(a:K, b:String):Bool return a == b;
	static function len<K:String>(k:K):Int return k.length;
	static function join<K:String>(a:K, b:K):String return a + "-" + b;
	static function asText<K:String>(k:K):String return k;
	static function groupBy<T, K:String>(items:Array<T>, key:T->K):Map<String, Array<T>> {
		var out = new Map<String, Array<T>>();
		for (i in items) { var k = key(i); if (!out.exists(k)) out.set(k, []); out.get(k).push(i); }
		return out;
	}
	static function main() {
		Sys.println(len("abc"));
		Sys.println(join("a", "b"));
		Sys.println(asText("t").toUpperCase());
		var g = groupBy([1, 2, 3], i -> i % 2 == 0 ? "even" : "odd");
		Sys.println(g.get("odd")); Sys.println(g.get("even"));
		var index = new Index<Kind, Int>().add(Red, 1).add(Blue, 2).add(Red, 3);
		Sys.println(index.describe()); Sys.println(index.get(Red)); Sys.println(index.keys().length);
		Sys.println(index.keys()[1] == Blue);
		var plain = new Index<String, String>().add("x", "y"); Sys.println(plain.describe() + plain.get("z"));
		Sys.println(same("a", "a")); Sys.println(len(Red)); Sys.println(rank(Blue) + rank("red") + rank("x")); Sys.println(smaller("b", "a")); Sys.println(smaller(Red, Blue));
	}
}
