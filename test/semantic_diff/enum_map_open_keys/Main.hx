import haxe.ds.EnumValueMap; import haxe.ds.Option;
enum Key<T> { One(v:T); Many(v:Array<T>); Sub(k:Key<T>); }
class Store<K:EnumValue, V> { var m = new EnumValueMap<K, V>(); public function new() {} public function put(k:K, v:V):Store<K, V> { m.set(k, v); return this; } public function get(k:K):Null<V> return m.get(k); }
class Main { static function main() {
	var s = new Store<Key<String>, Int>().put(One("a"), 1).put(Many(["a", "b"]), 2).put(Sub(One("a")), 3); Sys.println(s.get(One("a"))); Sys.println(s.get(Many(["a", "b"]))); Sys.println(s.get(Sub(One("a")))); Sys.println(s.get(Many(["a"])) == null);
	var o = new Store<Option<Float>, String>().put(Some(0.5), "half").put(None, "none"); Sys.println(o.get(Some(0.5))); Sys.println(o.get(None));
	var t:Map<Key<Int>, Array<Int>> = []; t[One(1)] = [1]; t[One(1)].push(2); Sys.println(t[One(1)].length); for (k => v in t) switch k { case One(x): Sys.println(x + v.length); case _: }
} }
