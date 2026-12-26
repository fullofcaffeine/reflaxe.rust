typedef Pt = {x:Int, y:Int};
class Heap<T> { final less:(T, T) -> Bool; final a:Array<T> = []; public var length(get, never):Int; function get_length() return a.length; public function new(less) this.less = less;
	public function push(v:T) { a.push(v); var i = a.length - 1; while (i > 0) { var p = (i - 1) >> 1; if (!less(a[i], a[p])) break; swap(i, p); i = p; } }
	public function pop():Null<T> { if (a.length == 0) return null; var top = a[0], last = a.pop(); if (a.length > 0) { a[0] = last; var i = 0; while (true) { var l = 2 * i + 1, r = l + 1, m = i; if (l < a.length && less(a[l], a[m])) m = l; if (r < a.length && less(a[r], a[m])) m = r; if (m == i) break; swap(i, m); i = m; } } return top; }
	inline function swap(i:Int, j:Int) { var t = a[i]; a[i] = a[j]; a[j] = t; } }
class Board { public final w:Int; public final h:Int; final cells:Array<Array<String>>; public function new(text:String) { cells = [for (l in text.split("\n")) if (l != "") l.split("")]; h = cells.length; w = cells[0].length; }
	public function find(c:String):Null<Pt> { for (y => row in cells) for (x => v in row) if (v == c) return {x: x, y: y}; return null; }
	public function around(p:Pt):Array<Pt> { var out = []; for (d in [[1, 0], [-1, 0], [0, 1], [0, -1]]) { var x = p.x + d[0], y = p.y + d[1]; if (x >= 0 && y >= 0 && x < w && y < h && cells[y][x] != "#") out.push({x: x, y: y}); } return out; }
	public function cost(p:Pt):Int return switch (cells[p.y][p.x]) { case "~": 5; case "." | "S" | "E": 1; case c = "1" | "2": Std.parseInt(c); case _: 100; }
	public function mark(p:Pt, c = "*") if (cells[p.y][p.x] == ".") cells[p.y][p.x] = c; public function toString() return cells.map(r -> r.join("")).join("\n"); }
class Main {
	static function route(b:Board, from:Pt, to:Pt):Null<{steps:Array<Pt>, cost:Int}> { var dist = new Map<String, Int>(), back:Map<String, Pt> = [], open = new Heap<{p:Pt, d:Int}>((a, b) -> a.d < b.d); final key = (p:Pt) -> p.x + ":" + p.y; dist[key(from)] = 0; open.push({p: from, d: 0});
		while (open.length > 0) { var cur = open.pop(); if (cur.d > dist[key(cur.p)]) continue; if (cur.p.x == to.x && cur.p.y == to.y) { var steps = [], at:Null<Pt> = to; while (at != null) { steps.unshift(at); at = back[key(at)]; } return {steps: steps, cost: cur.d}; }
			for (n in b.around(cur.p)) { var d = cur.d + b.cost(n), k = key(n); if (!dist.exists(k) || d < dist[k]) { dist[k] = d; back[k] = cur.p; open.push({p: n, d: d}); } } } return null; }
	static function main() { var b = new Board("S..#....\n.#.~.##.\n.#.#..#.\n.~.2#.#E\n"); var r = route(b, b.find("S"), b.find("E")); if (r == null) Sys.println("none"); else { for (p in r.steps) b.mark(p); Sys.println(r.cost + " " + r.steps.length); Sys.println(b); }
		Sys.println(route(new Board("S#E"), {x: 0, y: 0}, {x: 2, y: 0}) == null); var words = new Heap<String>((a, b) -> a > b); for (w in "the quick brown fox jumps".split(" ")) words.push(w); Sys.println([while (words.length > 0) words.pop()].join(" "));
		var life = [for (y in 0...6) [for (x in 0...6) (x == 1 && y == 0) || (x == 2 && y == 1) || (y == 2 && x < 3)]]; for (_ in 0...4) life = [for (y in 0...6) [for (x in 0...6) { var n = 0; for (dy in -1...2) for (dx in -1...2) if ((dx != 0 || dy != 0) && life[(y + dy + 6) % 6][(x + dx + 6) % 6]) n++; n == 3 || life[y][x] && n == 2; }]]; Sys.println(life.map(r -> r.map(c -> c ? "#" : ".").join("")).join("\n")); }
}
