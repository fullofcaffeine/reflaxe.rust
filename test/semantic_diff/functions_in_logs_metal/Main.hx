class Log<T> {
	final items:Array<T> = [];
	public function new() {}
	public function add(item:T):Log<T> { items.push(item); return this; }
	public function last():T return items[items.length - 1];
	public function loose():Dynamic return items[0]; // dynamic-usage-guard: allow the test holds text in an untyped value
	public function toString():String return "log " + items;
}
class Signal<T> {
	public final all = new Log<T->Void>();
	public function new() {}
}
class Main {
	static function main() {
		var s = new Signal<Int>(); s.all.add(v -> Sys.println("got " + v)); s.all.last()(4);
	}
}
