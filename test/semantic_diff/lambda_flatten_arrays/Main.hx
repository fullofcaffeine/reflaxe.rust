// Lambda.flatten and flatMap over arrays, lists and values with their own iterator.
using Lambda;
class Range { final n:Int; public function new(n:Int) this.n = n; public function iterator():Iterator<Int> return [for (i in 0...n) i].iterator(); }
class Main {
	static function nested(rows:Iterable<Iterable<Int>>):Int { var sum = 0; for (row in rows) for (x in row) sum += x; return sum; }
	static function main() {
		var rows = [[1], [2, 3], []];
		Sys.println(rows.flatten() + " " + [[1], [2, 3]].flatten().length + " " + [["a"], ["b", "c"]].flatten().join("-"));
		Sys.println([1, 2].flatMap(n -> [n, n * 10]) + " " + ["ab", "c"].flatMap(s -> s.split("")).length);
		Sys.println([1, 2, 3].flatMap(n -> new Range(n)));
		var list = new List<Array<Int>>(); list.add([4, 5]); list.add([6]); Sys.println(list.flatten());
		Sys.println(nested([[1, 2], [3]]) + nested(rows));
	}
}
