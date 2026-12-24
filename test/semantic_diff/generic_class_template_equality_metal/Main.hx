// A comparison in a `@:generic` class.
@:generic class GBag<T> {
	var items:Array<T> = [];
	public function new() {}
	public function add(i:T) { items.push(i); return this; }
	public function has(i:T):Bool { for (o in items) if (o == i) return true; return false; }
}
class Main {
	static function main() {
		var g = new GBag<String>().add("a"); Sys.println(g.has("a") + " " + g.has("b"));
	}
}
