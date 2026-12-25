// A map leaves a generic function or object where its key type was open.
enum Key { A; B(n:Int); }
class Index<K, V> { public var items:Map<K, V>; public var spare:Null<Map<K, V>>; public function new(items) this.items = items; public function all():Map<K, V> return items; public function find(ok:Bool):Null<Map<K, V>> return ok ? items : null; public function add(k:K, v:V) { items[k] = v; return this; } }
class Main {
	static function put<K>(k:K, m:Map<K, Int>):Map<K, Int> { m[k] = 1; return m; }
	static function merge<K, V>(a:Map<K, V>, b:Map<K, V>):Map<K, V> { for (k => v in b) a[k] = v; return a; }
	static function text(m:Map<String, Int>) { var ks = [for (k in m.keys()) k]; ks.sort(Reflect.compare); return [for (k in ks) k + m[k]].join(","); }
	static function main() {
		var g = put("a", new Map<String, Int>()); Sys.println(g["a"] + " " + g.exists("b")); g["c"] = 3; Sys.println(text(put("z", g)));
		var n = put(5, [1 => 2]); Sys.println(n[5] + n[1]); var e = put(B(2), new Map<Key, Int>()); Sys.println(e[B(2)] + " " + e.exists(A));
		Sys.println(text(merge(["p" => 1], merge(["q" => 2], ["r" => 3]))));
		var i = new Index(["k" => 1]); i.add("l", 2); Sys.println(text(i.items)); Sys.println(text(i.all())); Sys.println(i.find(false) == null); Sys.println(text(i.find(true))); i.items = ["new" => 9]; Sys.println(text(i.all())); Sys.println(i.spare == null); i.spare = i.items; Sys.println(text(i.spare));
	}
}
