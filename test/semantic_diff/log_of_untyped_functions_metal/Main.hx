class Log<T> {
	public final items:Array<T> = [];
	public function new() {}
	public function add(item:T):Log<T> { items.push(item); return this; }
}
class Main {
	static function main() {
		var log = new Log<Void->Dynamic>(); // dynamic-usage-guard: allow test of an untyped function result
		log.add(() -> 3).add(() -> "text").add(() -> [1, 2]);
		for (f in log.items) Sys.println(f());
		var one = new Log<Dynamic->Void>(); // dynamic-usage-guard: allow test of an untyped parameter
		one.add(v -> Sys.println("got " + v));
		one.items[0](5);
	}
}
