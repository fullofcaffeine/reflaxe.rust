class Holder { public var run:() -> Int; public function new() run = () -> 2; }
class Gen<T> { public var run:() -> T; public var take:T -> String; public function new(value:T) { run = () -> value; take = given -> "took " + Std.string(given); } }
class Deep<A> extends Gen<Array<A>> { public function new(value:A) super([value]); }
class Main {
	static function open<V, T:{function run():V;}>(item:T):V return item.run();
	static function size<T:{function run():Array<Int>;}>(item:T):Int return item.run().length;
	static function number<T:{function run():Int;}>(item:T):Int return item.run() + 1;
	static function text<T:{function run():String;}>(item:T):String return item.run() + "!";
	static function take<T:{function take(value:Int):String;}>(item:T):String return item.take(5);
	static function main() {
		var holder = new Holder();
		Sys.println(open(holder) + 1);
		holder.run = () -> 5;
		Sys.println(open(holder));
		Sys.println(size(new Deep(1)));
		var gen = new Gen(4);
		Sys.println(number(gen) + " " + take(gen));
		gen.run = () -> 40;
		Sys.println(number(gen));
		Sys.println(text(new Gen("w")));
	}
}
