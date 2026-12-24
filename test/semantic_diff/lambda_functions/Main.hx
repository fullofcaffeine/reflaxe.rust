// Lambda's functions called on objects with their own iterator, on nested arrays, and used as values (haxe_rust-2kh5).
class Counter { var n = 0; final max:Int; public function new(max) this.max = max; public function hasNext() return n < max; public function next() return n++; }
class Range { final max:Int; public function new(max) this.max = max; public function iterator() return new Counter(max); }
class Main {
	static function total<T>(items:Iterable<T>, size:T->Int):Int return Lambda.fold(items, (item, sum) -> sum + size(item), 0);
	static function main() {
		var range = new Range(4);
		Sys.println(Lambda.find(range, i -> i > 1) + " " + Lambda.find(range, i -> i > 9) + " " + Lambda.flatten([range, new Range(2)]) + " " + Lambda.has(range, 3));
		Sys.println(total(range, i -> i * 2) + " " + total(["a", "bcd"], s -> s.length));
		var fold = Lambda.fold, map = Lambda.map;
		Sys.println(fold([1, 2, 3], (i:Int, sum:Int) -> sum + i, 10) + " " + map(["x", "y"], (s:String) -> s + s));
		Sys.println(Lambda.array(Lambda.mapi(range, (i, v) -> i * v)) + " " + Lambda.count(range, v -> v % 2 == 0) + " " + Lambda.empty(new Range(0)));
	}
}
