abstract Maybe(Null<Int>) from Null<Int> to Null<Int> {
	public function isNone():Bool
		return this == null;

	public function or(other:Int):Int
		return this == null ? other : this;
}

abstract Name(Null<String>) from Null<String> to Null<String> {
	public inline function shown():String
		return this == null ? "-" : this;
}

/** An abstract over an abstract over a nullable number. **/
abstract Level(Maybe) from Maybe {
	public function known():Bool
		return !this.isNone();
}

/** Only nullable when its type argument is. **/
abstract Wrapped<T>(T) from T to T {}

abstract Score(Null<Float>) {
	public function new(value:Null<Float>)
		this = value;

	public function get():Null<Float>
		return this;

	@:op(A + B) static function add(a:Score, b:Score):Score
		return new Score(a.get() == null ? b.get() : a.get() + (b.get() == null ? 0 : b.get()));
}

class Holder {
	public var first:Maybe;
	public var second:Maybe = 5;

	public function new() {}
}

/** An abstract over `Null<Int>` holds null in variables, fields, arrays, maps, parameters and results. **/
class Main {
	static function pass(value:Maybe):Maybe
		return value;

	static function main() {
		var empty:Maybe = null;
		Sys.println(empty.isNone() + " " + empty.or(7));
		var missing:Null<Int> = null;
		var stored:Maybe = missing;
		var back:Null<Int> = stored;
		Sys.println(back + " " + stored);
		var three:Maybe = 3;
		Sys.println(three.isNone() + " " + three.or(7) + " " + pass(three).or(1) + " " + pass(null).isNone());
		var holder = new Holder();
		Sys.println(holder.first.isNone() + " " + holder.second.or(0));
		holder.second = null;
		holder.first = 9;
		Sys.println(holder.second.isNone() + " " + holder.first.or(0));
		var list:Array<Maybe> = [1, null, 3];
		list.push(null);
		Sys.println(list[1].isNone() + " " + list[2].or(0) + " " + list.length + " " + list[3].isNone());
		var name:Name = (null : Null<String>);
		Sys.println(name.shown());
		name = "x";
		Sys.println(name.shown());
		var level:Level = empty;
		Sys.println(level.known());
		level = three;
		Sys.println(level.known());
		var wrapped:Wrapped<Null<Int>> = null;
		var plain:Wrapped<Int> = 4;
		Sys.println(wrapped + " " + plain);
		var sum = new Score(null) + new Score(2.5);
		Sys.println(sum.get());
		Sys.println((new Score(1.5) + sum).get());
		var byKey = new Map<String, Maybe>();
		byKey["a"] = null;
		byKey["b"] = 4;
		Sys.println(byKey["b"].or(1) + " " + byKey.exists("a") + " " + byKey["a"].isNone());
	}
}
