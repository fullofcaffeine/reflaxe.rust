class Log<T> {
	final items:Array<T> = [];
	public function new() {}
	public function add(item:T):Log<T> { items.push(item); return this; }
	public function last():T return items[items.length - 1];
	public function toString():String return "log " + items;
}
class Wrap<T> {
	public final maps = new Log<T->T>();
	public function new() {}
}
class Main {
	static function main() {
		var w = new Wrap<Int>(); w.maps.add(v -> v + 1); Sys.println(w.maps.last()(1));
		var v = new Log<Int->Void>().add(v -> Sys.println("v" + v)); v.last()(2);
		var z = new Log<Void->Void>().add(() -> Sys.println("z")); z.last()();
	}
}
