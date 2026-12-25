class Holder<T> {
	public var make:Void->T;
	var items:Array<T>;
	public function new(v:T) { make = () -> v; items = [v]; }
	public function getter():Void->T return () -> items[0];
	public function map<R>(f:T->R):Holder<R> return new Holder(f(items[0]));
}
class Main {
	static function constant<T>(v:T):Void->T return () -> v;
	static function main() {
		var h = new Holder(3);
		Sys.println(h.make() + h.getter()());
		Sys.println(h.map(v -> "s" + v).make());
		Sys.println(constant("k")());
	}
}
