import haxe.ds.Vector;
enum Cell { Empty; Full(n:Int); }
class Ring<T> {
	var slots:Vector<T>; var at = 0;
	public function new(size:Int) slots = new Vector(size);
	public function push(v:T):Void { if (at == slots.length) grow(); slots[at++] = v; }
	function grow():Void { var next = new Vector<T>(slots.length * 2); Vector.blit(slots, 0, next, 0, slots.length); slots = next; }
	public function list():Array<T> return [for (i in 0...at) slots[i]];
}
class Main {
	static function filled<T>(n:Int, make:Int->T):Vector<T> { var v = new Vector<T>(n); for (i in 0...n) v[i] = make(i); return v; }
	static function twice<T>(v:Vector<T>):Vector<T> { var r = new Vector<T>(v.length * 2); for (i in 0...v.length) { r[i] = v[i]; r[v.length + i] = v[i]; } return r; }
	static function main() {
		var names = new Ring<String>(1); for (n in ["a", "b", "c"]) names.push(n); Sys.println(names.list().join(","));
		var nums = new Ring<Int>(2); for (n in 0...5) nums.push(n * n); Sys.println(nums.list().join(","));
		var flags = new Ring<Bool>(1); flags.push(true); flags.push(false); Sys.println(flags.list().join(","));
		var rows = new Ring<Array<Int>>(1); rows.push([1]); rows.push([2, 3]); Sys.println(rows.list().length);
		var maybe = new Ring<Null<Cell>>(1); maybe.push(Full(4)); maybe.push(null); maybe.push(Empty); Sys.println(maybe.list().map(c -> c == null ? "none" : "cell").join(","));
		Sys.println(twice(filled(3, i -> "n" + i)).toArray().join(" ")); Sys.println(twice(filled(2, i -> i + 0.5)).join(" "));
		Sys.println(filled(3, i -> i).map(i -> "x" + i).join(";"));
	}
}
