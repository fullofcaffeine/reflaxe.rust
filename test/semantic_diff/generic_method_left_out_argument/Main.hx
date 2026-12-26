class Gen<K> {
	public var k:Null<K>; public function new(?k:K) this.k = k;
	public function or<V>(?v:V, ?k2:K):String return Std.string(v) + Std.string(k2) + Std.string(k);
}
class Main {
	static function main() {
		var g = new Gen<Int>(); Sys.println(g.or());
		Sys.println(new Gen<String>("k").or());
	}
}
