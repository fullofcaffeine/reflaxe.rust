class Range<T:Float> {
	final low:T;
	final high:T;

	public function new(low:T, high:T) {
		this.low = low;
		this.high = high;
	}

	public function middle():Float return 0.5 * (low + high);
	public function positive():Bool return 0 < low && 10 > high;
	public function left(n:Int):Float return n - low;
}

class Main {
	static function twice<T:Float>(v:T):Float return 2 * v;
	static function next<T:Float>(v:T):T return cast 1 + v;
	static function rest<T:Int>(v:T):Int return 10 - v;
	static function flip<T:Int>(v:T):Int return ~v;
	static function table<T:Float>(n:Int, v:T):Array<Float> return [for (i in 0...n) i * v];
	static function orAdd<T:Float>(a:Null<T>, b:T):T return a == null ? b : a + b;
	static function orZero<T:Float>(a:Null<T>):Float {
		if (a == null)
			return 0;
		return 2 * a + 1;
	}
	static function count<T:Float>(from:T, to:T):Int {
		var steps = 0;
		var at = from;
		while (at < to) {
			at++;
			steps += 1;
		}
		return steps;
	}

	static function main() {
		Sys.println(twice(3) + " " + twice(1.25));
		Sys.println(next(3) + " " + next(1.5));
		Sys.println(rest(4) + " " + flip(5));
		Sys.println(table(3, 2) + " " + table(3, 0.5));
		Sys.println(orAdd(null, 3) + " " + orAdd(1.5, 3) + " " + orAdd(2, 3));
		var none:Null<Int> = null;
		Sys.println(orZero(none) + " " + orZero(4) + " " + orZero(0.5));
		Sys.println(count(1, 4) + " " + count(0.5, 3));
		var r = new Range(1, 4);
		Sys.println(r.middle() + " " + r.positive() + " " + r.left(3));
		Sys.println(new Range(0.5, 12.5).positive());
	}
}
