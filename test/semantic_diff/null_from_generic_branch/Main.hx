// A function that returns T can give null from one side of a condition, a switch or a try.
class Holder<T> {
	final items:Array<T>;
	public function new(items:Array<T>) this.items = items;
	public function at(i:Int):T return i < items.length ? items[i] : null;
	public function last():T { var found = items.length > 0 ? items[items.length - 1] : null; return found; }
}
class Main {
	static function pick<T>(a:Array<T>, i:Int):T return i < a.length ? a[i] : null;
	static function block<T>(a:Array<T>, i:Int):T return if (i < a.length) { var v = a[i]; v; } else { null; };
	static function choose<T>(v:T, n:Int):T return switch n { case 0: v; case 1: null; case _: n > 5 ? v : null; };
	static function safe<T>(f:Void->T):T return try f() catch (e:String) null;
	static function assigned<T>(v:T, on:Bool):T { var r:T; r = on ? v : null; return r; }
	static function pass<T>(v:T):T return v;
	static function argument<T>(v:T, on:Bool):T return pass(on ? v : null);
	static function main() {
		trace(pick(["a"], 0) + " " + pick(["a"], 1));
		trace(pick([[1]], 1) == null);
		var f:Null<Float> = pick([(1.5 : Null<Float>)], 1);
		trace(f);
		trace(pick([new Holder([1])], 3) == null);
		trace(block(["x"], 0) + block(["x"], 1));
		trace([for (n in [0, 1, 2, 9]) choose("c", n)]);
		trace(safe(() -> "fine") + " " + safe(function():String throw "bad"));
		trace(assigned("q", true) + assigned("q", false));
		trace(argument("w", true) + argument("w", false));
		var h = new Holder(["one"]);
		trace(h.at(0) + " " + h.at(4) + " " + h.last() + " " + new Holder(([] : Array<String>)).last());
	}
}
