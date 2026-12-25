// Graph search with classes, a priority queue and a grid.
class PriorityQueue<T> {
	final heap:Array<{item:T, cost:Int}> = [];
	public var length(get, never):Int; function get_length() return heap.length;
	public function new() {}
	public function push(item:T, cost:Int) { heap.push({item: item, cost: cost}); var i = heap.length - 1; while (i > 0) { var p = (i - 1) >> 1; if (heap[p].cost <= heap[i].cost) break; swap(i, p); i = p; } }
	public function pop():Null<T> { if (heap.length == 0) return null; var top = heap[0]; var last = heap.pop(); if (heap.length > 0) { heap[0] = last; var i = 0; while (true) { var l = 2 * i + 1, r = l + 1, m = i; if (l < heap.length && heap[l].cost < heap[m].cost) m = l; if (r < heap.length && heap[r].cost < heap[m].cost) m = r; if (m == i) break; swap(i, m); i = m; } } return top.item; }
	function swap(a:Int, b:Int) { var t = heap[a]; heap[a] = heap[b]; heap[b] = t; }
}
@:structInit class Point { public final x:Int; public final y:Int; public function key() return '$x:$y'; }
class Main {
	static final GRID = ["S..#....", ".#.#.##.", ".#...#..", ".####.#.", "......#E"];
	static function find(c:String):Point { for (y => row in GRID) { var x = row.indexOf(c); if (x >= 0) return {x: x, y: y}; } throw 'no $c'; }
	static function neighbours(p:Point):Array<Point> return [for (d in [[0, 1], [1, 0], [0, -1], [-1, 0]]) { var q:Point = {x: p.x + d[0], y: p.y + d[1]}; if (q.y >= 0 && q.y < GRID.length && q.x >= 0 && q.x < GRID[q.y].length && GRID[q.y].charAt(q.x) != "#") q; }];
	static function main() {
		var start = find("S"), goal = find("E"); var queue = new PriorityQueue<Point>(); queue.push(start, 0);
		var cost = [start.key() => 0]; var from = new Map<String, Point>(); var visited = 0;
		while (queue.length > 0) { var p = queue.pop(); visited++; if (p.key() == goal.key()) break;
			for (n in neighbours(p)) { var c = cost[p.key()] + 1; var old = cost[n.key()]; if (old == null || c < old) { cost[n.key()] = c; from[n.key()] = p; queue.push(n, c); } } }
		var path = [goal]; while (path[0].key() != start.key()) path.unshift(from[path[0].key()]);
		Sys.println(cost[goal.key()]); Sys.println(path.map(p -> p.key()).join(" ")); Sys.println(visited > 10);
		var marks = [for (p in path) p.key() => true]; for (y in 0...GRID.length) Sys.println([for (x in 0...GRID[y].length) marks.exists('$x:$y') ? "*" : GRID[y].charAt(x)].join(""));
		try find("Q") catch (e:String) Sys.println("caught " + e);
	}
}
