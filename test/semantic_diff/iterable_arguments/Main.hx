// Arrays, lists and maps given to functions that take any Iterable; empty arrays of no particular type.
class Main {
	static function total(it:Iterable<Int>):Int { var n = 0; for (x in it) n += x; for (x in it) n += x; return n; }
	static function keys<T>(it:KeyValueIterable<Int, T>):String { var s = ""; for (k => v in it) s += k + "=" + v + ";"; return s; }
	static function main() {
		Sys.println(Lambda.empty([])); Sys.println(Lambda.count([1, 2]));
		var a = []; Sys.println(a.length); var n = null; Sys.println(n == null);
		Sys.println([null].length); Sys.println(Std.string(null)); Sys.println([] == null);
		var live = [1, 2]; Sys.println(total(live)); live.push(3); Sys.println(total(live));
		Sys.println(keys(["a", "b"]));
		var l = new List<Int>(); l.add(4); Sys.println(total(l));
		var m = ["x" => 1, "y" => 2]; Sys.println(total(m));
		Sys.println(Lambda.map(live, x -> x * 2)); Sys.println(Lambda.fold(live, (x, y) -> x + y, 0));
		Sys.println(Lambda.array(m).length + Lambda.list(live).length);
	}
}
