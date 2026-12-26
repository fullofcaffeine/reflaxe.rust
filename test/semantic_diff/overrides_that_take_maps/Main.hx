class Cache<K, V> {
	var m:Map<K, V>;
	public function new(m:Map<K, V>) this.m = m;
	public function put(o:Map<K, V>):Void for (k in o.keys()) m.set(k, o.get(k));
	public function get(k:K):Null<V> return m.get(k);
	public function all():Map<K, V> return m;
}
class StrCache<V> extends Cache<String, V> {
	public var puts = 0;
	public function new() super(new Map<String, V>());
	override public function put(o:Map<String, V>):Void { puts++; super.put(o); }
	override public function all():Map<String, V> { puts += 10; return super.all(); }
}
class IntCache extends Cache<Int, String> {
	override public function put(o:Map<Int, String>):Void { o[0] = "zero"; super.put(o); }
}
interface Lookup<K, V> {
	function table():Map<K, V>;
	function merge(other:Map<K, V>):Int;
}
class Base<K, V> implements Lookup<K, V> {
	final own:Map<K, V>;
	public function new(own:Map<K, V>) this.own = own;
	public function table():Map<K, V> return own;
	public function merge(other:Map<K, V>):Int { var n = 0; for (k in other.keys()) { own.set(k, other.get(k)); n++; } return n; }
}
class StrBase<V> extends Base<String, V> { public function new() super(new Map<String, V>()); }
class Fixed implements Lookup<String, Int> {
	var t:Map<String, Int> = ["seed" => 1];
	public function new() {}
	public function table():Map<String, Int> return t;
	public function merge(other:Map<String, Int>):Int { t = other; return -1; }
}
class Main {
	static function names<V>(l:Lookup<String, V>):String {
		var keys = [for (k in l.table().keys()) k];
		keys.sort((a, b) -> a < b ? -1 : 1);
		return keys.join(",");
	}
	static function main() {
		var c = new StrCache<Int>();
		c.put(["a" => 1]);
		var b:Cache<String, Int> = c;
		b.put(["b" => 2]);
		Sys.println(c.get("b") + " " + c.puts);
		Sys.println(b.all().get("a") + " " + c.all().exists("b") + " " + c.puts);
		var i:Cache<Int, String> = new IntCache(new Map());
		i.put([5 => "five"]);
		Sys.println(i.get(0) + i.get(5) + i.get(6));
		for (l in ([new StrBase<Int>(), new Base<String, Int>(new Map()), new Fixed()] : Array<Lookup<String, Int>>)) {
			Sys.println(l.merge(["x" => 3, "y" => 4]) + " " + names(l) + " " + l.table()["x"]);
		}
	}
}
