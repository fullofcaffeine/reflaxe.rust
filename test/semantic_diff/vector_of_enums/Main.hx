import haxe.ds.Vector;
enum Cell { Empty; Full(n:Int); }
class Grid<T> {
	final cells:Vector<T>; final width:Int;
	public function new(width:Int, height:Int, start:T) { this.width = width; cells = new Vector<T>(width * height); for (i in 0...cells.length) cells[i] = start; }
	public function set(x:Int, y:Int, value:T):Void cells[y * width + x] = value;
	public function get(x:Int, y:Int):T return cells[y * width + x];
	public function count(test:T->Bool):Int { var n = 0; for (c in cells) if (test(c)) n++; return n; }
}
class Main {
	static function show(c:Cell):String return switch (c) { case Empty: "."; case Full(n): "" + n; };
	static function main() {
		var g = new Grid<Cell>(3, 2, Empty); g.set(1, 1, Full(7)); g.set(2, 0, Full(3));
		for (y in 0...2) Sys.println([for (x in 0...3) show(g.get(x, y))].join(" "));
		Sys.println(g.count(c -> c.match(Full(_))));
		var v = new Vector<Cell>(3); v[0] = Full(1); v[1] = Empty; v[2] = Full(2);
		Sys.println([for (c in v) show(c)].join(","));
		var copy = v.copy(); copy[0] = Empty; Sys.println(show(v[0]) + show(copy[0])); Sys.println(v.toArray().map(show).join("|"));
		var words = new Grid<String>(2, 1, "a"); words.set(1, 0, "b"); Sys.println(words.get(0, 0) + words.get(1, 0));
	}
}
