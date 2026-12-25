// Priority queue, Dijkstra, union-find, topological order and memoized recursion.
class Heap<T> { final a:Array<T> = []; final less:(T, T) -> Bool; public var size(get, never):Int; inline function get_size() return a.length;
	public function new(less) this.less = less;
	public function push(v:T) { a.push(v); var i = a.length - 1; while (i > 0) { var p = (i - 1) >> 1; if (!less(a[i], a[p])) break; swap(i, p); i = p; } }
	public function pop():Null<T> { if (a.length == 0) return null; var top = a[0], last = a.pop(); if (a.length > 0) { a[0] = last; var i = 0; while (true) { var l = 2 * i + 1, r = l + 1, m = i; if (l < a.length && less(a[l], a[m])) m = l; if (r < a.length && less(a[r], a[m])) m = r; if (m == i) break; swap(i, m); i = m; } } return top; }
	inline function swap(i:Int, j:Int) { var t = a[i]; a[i] = a[j]; a[j] = t; } }
typedef Edge = {to:String, cost:Int};
class Graph { final edges:Map<String, Array<Edge>> = []; public function new() {}
	public function edge(a:String, b:String, cost:Int, both = true) { for (n in [a, b]) if (!edges.exists(n)) edges[n] = []; edges[a].push({to: b, cost: cost}); if (both) edges[b].push({to: a, cost: cost}); return this; }
	public function path(from:String, to:String):Null<{cost:Int, nodes:Array<String>}> { var dist = [from => 0], prev = new Map<String, String>(); var q = new Heap<{n:String, d:Int}>((x, y) -> x.d < y.d); q.push({n: from, d: 0});
		while (q.size > 0) { var c = q.pop(); if (c.d > dist[c.n]) continue; if (c.n == to) break; for (e in edges[c.n]) { var d = c.d + e.cost; if (!dist.exists(e.to) || d < dist[e.to]) { dist[e.to] = d; prev[e.to] = c.n; q.push({n: e.to, d: d}); } } }
		if (!dist.exists(to)) return null; var nodes = [to], at = to; while (prev.exists(at)) nodes.unshift(at = prev[at]); return {cost: dist[to], nodes: nodes}; }
	public function order():Array<String> { var state = new Map<String, Int>(), out = []; function visit(n:String) switch state[n] { case 1: throw 'cycle at $n'; case 2: case _: state[n] = 1; for (e in edges[n]) visit(e.to); state[n] = 2; out.unshift(n); } var names = [for (k in edges.keys()) k]; names.sort((a, b) -> a > b ? -1 : 1); for (n in names) visit(n); return out; } }
class Sets { final parent:Array<Int>; public var count:Int; public function new(n) { parent = [for (i in 0...n) i]; count = n; } public function find(i:Int):Int return parent[i] == i ? i : parent[i] = find(parent[i]); public function join(a, b) { var x = find(a), y = find(b); if (x == y) return false; parent[x] = y; count--; return true; } }
class Main { static function memo<K:Int, V>(f:(K->V, K) -> V):K->V { var seen = new Map<Int, V>(); function go(k:K):V { if (seen.exists(k)) return seen[k]; var v = f(go, k); seen[k] = v; return v; } return go; }
	static function main() { var g = new Graph().edge("a", "b", 7).edge("a", "c", 3).edge("c", "b", 1).edge("b", "d", 2).edge("c", "d", 8).edge("x", "y", 1); var p = g.path("a", "d"); Sys.println(p.cost + " " + p.nodes.join(">")); Sys.println(g.path("a", "x") == null);
		var t = new Graph().edge("shoes", "walk", 0, false).edge("socks", "shoes", 0, false).edge("coat", "walk", 0, false); Sys.println(t.order().join(" ")); try t.edge("walk", "socks", 0, false).order() catch (e:String) Sys.println(e);
		var s = new Sets(6); Sys.println([s.join(0, 1), s.join(1, 2), s.join(0, 2), s.join(4, 5)].join(",") + " " + s.count); var fib = memo((self, n) -> n < 2 ? n : self(n - 1) + self(n - 2)); Sys.println(fib(40));
		var h = new Heap<String>((a, b) -> a.length < b.length || a.length == b.length && a < b); for (w in "the quick brown fox jumps over a lazy dog".split(" ")) h.push(w); Sys.println([while (h.size > 0) h.pop()].join(" ")); Sys.println(h.pop() == null); } }
