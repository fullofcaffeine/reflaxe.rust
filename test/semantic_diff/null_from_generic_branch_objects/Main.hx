// A function that returns T gives null from one side of a condition for objects, arrays and nullable numbers.
class Item { public final n:Int; public function new(n:Int) this.n = n; public function toString() return "item" + n; }
class Main {
	static function pick<T>(a:Array<T>, i:Int):T return i < a.length ? a[i] : null;
	static function choose<T>(v:T, n:Int):T return switch n { case 0: v; case 1: null; case _: n > 5 ? v : null; };
	static function safe<T>(f:Void->T):T return try f() catch (e:String) null;
	static function main() {
		var items = [new Item(1)];
		Sys.println(pick(items, 0).n + " " + (pick(items, 1) == null));
		Sys.println(pick([[1, 2]], 0).length + " " + (pick([[1]], 1) == null));
		var f:Null<Float> = pick([(1.5 : Null<Float>)], 1); Sys.println(f == null);
		Sys.println([for (n in [0, 1, 2, 9]) choose(items[0], n) == null]);
		Sys.println((safe(() -> items[0]) == null) + " " + (safe(function():Item throw "bad") == null));
	}
}
