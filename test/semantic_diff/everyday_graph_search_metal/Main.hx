// Priority queue, graph search and memoized functions.
class Heap<T> {
	final items:Array<T> = [];
	final before:(T, T) -> Bool;
	public var length(get, never):Int;
	public function new(before:(T, T) -> Bool) this.before = before;
	inline function get_length() return items.length;
	public function push(item:T):Void {
		items.push(item);
		var i = items.length - 1;
		while (i > 0) {
			var parent = (i - 1) >> 1;
			if (!before(items[i], items[parent])) break;
			swap(i, parent);
			i = parent;
		}
	}
	public function pop():Null<T> {
		if (items.length == 0) return null;
		var top = items[0];
		var last = items.pop();
		if (items.length > 0) {
			items[0] = last;
			var i = 0;
			while (true) {
				var best = i;
				for (child in [2 * i + 1, 2 * i + 2]) if (child < items.length && before(items[child], items[best])) best = child;
				if (best == i) break;
				swap(i, best);
				i = best;
			}
		}
		return top;
	}
	function swap(a:Int, b:Int):Void { var held = items[a]; items[a] = items[b]; items[b] = held; }
}
typedef Edge = {to:String, cost:Int};
typedef Step = {node:String, total:Int, ?from:Step};
class Graph {
	final edges:Map<String, Array<Edge>> = [];
	public function new() {}
	public function link(a:String, b:String, cost:Int):Graph {
		for (pair in [[a, b], [b, a]]) {
			if (!edges.exists(pair[0])) edges[pair[0]] = [];
			edges[pair[0]].push({to: pair[1], cost: cost});
		}
		return this;
	}
	public function route(start:String, goal:String):Null<Step> {
		var queue = new Heap<Step>((a, b) -> a.total < b.total || (a.total == b.total && a.node < b.node));
		var done = new Map<String, Bool>();
		queue.push({node: start, total: 0});
		var step:Null<Step>;
		while ((step = queue.pop()) != null) {
			if (step.node == goal) return step;
			if (done.exists(step.node)) continue;
			done[step.node] = true;
			for (edge in edges[step.node]) if (!done.exists(edge.to)) queue.push({node: edge.to, total: step.total + edge.cost, from: step});
		}
		return null;
	}
	public static function path(step:Null<Step>):String {
		var names = [];
		while (step != null) { names.unshift(step.node); step = step.from; }
		return names.join(">");
	}
}
class Main {
	static function memo<A, B>(key:A->String, f:(A -> B) -> A -> B):A->B {
		var known = new Map<String, B>();
		var self:A->B = null;
		self = function(a) { var k = key(a); if (known.exists(k)) return known[k]; var r = f(self, a); known[k] = r; return r; };
		return self;
	}
	static function main() {
		var heap = new Heap<Int>((a, b) -> a < b);
		for (n in [5, 3, 8, 1, 9, 2]) heap.push(n);
		var out = [while (heap.length > 0) heap.pop()];
		Sys.println(out.join(","));
		Sys.println(heap.pop() == null);
		var words = new Heap<String>((a, b) -> a.length > b.length || a.length == b.length && a < b);
		for (w in "the quick brown fox jumps over lazy dogs".split(" ")) words.push(w);
		var w = words.pop();
		while (w != null) { Sys.print(w + " "); w = words.pop(); }
		Sys.println("");
		var g = new Graph().link("A", "B", 4).link("A", "C", 1).link("C", "B", 2).link("B", "D", 5).link("C", "D", 8).link("X", "Y", 1);
		var found = g.route("A", "D");
		Sys.println(Graph.path(found) + " " + (found == null ? -1 : found.total));
		Sys.println(Graph.path(g.route("A", "Y")) + "|" + (g.route("A", "Y")?.total ?? -1));
		var fib = memo(Std.string, (self:Int->Float, n:Int) -> n < 2 ? n : self(n - 1) + self(n - 2));
		Sys.println(fib(40));
		var paths = memo((p:{x:Int, y:Int}) -> p.x + ":" + p.y, (self:{x:Int, y:Int}->Int, p:{x:Int, y:Int}) -> p.x == 0 || p.y == 0 ? 1 : self({x: p.x - 1, y: p.y}) + self({x: p.x, y: p.y - 1}));
		Sys.println(paths({x: 8, y: 8}));
	}
}
