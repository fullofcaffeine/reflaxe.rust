class Holder {
	public var run:() -> Int;
	public var calls = 0;
	public function new(run) this.run = run;
	public function count():Int return ++calls;
}
class Child extends Holder {}
class Main {
	static function twice<T:{function run():Int; function count():Int;}>(item:T):Int return item.run() + item.run() + item.count() * 100;
	static function main() {
		var n = 0;
		var holder = new Holder(() -> ++n);
		Sys.println(twice(holder));
		holder.run = () -> 10;
		Sys.println(twice(holder));
		var record:{function run():Int;} = holder;
		Sys.println(record.run());
		holder.run = () -> 4;
		Sys.println(record.run() + " " + holder.calls);
		Sys.println(twice(new Child(() -> 7)));
	}
}
