// generic containers, iterators, comprehension, observer callbacks
class Node<T> { public var value:T; public var next:Null<Node<T>>; public function new(v:T, ?n:Node<T>) { value = v; next = n; } }
class Linked<T> { var head:Null<Node<T>>; public var length(default, null) = 0; public function new() {}
	public function push(v:T):Linked<T> { head = new Node(v, head); length++; return this; } public function pop():Null<T> { if (head == null) return null; var v = head.value; head = head.next; length--; return v; }
	public function iterator():Iterator<T> { var c = head; return { hasNext: () -> c != null, next: () -> { var v = c.value; c = c.next; v; } }; }
	public function map<R>(f:T->R):Linked<R> { var out = new Linked<R>(); for (v in [for (x in this) x].map(f)) out.push(v); return out; }
	public function reverse():Void { var p:Null<Node<T>> = null; var c = head; while (c != null) { var n = c.next; c.next = p; p = c; c = n; } head = p; } }
class Signal<T> { final subs:Array<T->Void> = []; public function new() {} public function on(f:T->Void):Void->Void { subs.push(f); return () -> subs.remove(f); } public function emit(v:T) for (s in subs.copy()) s(v); }
class Cache<K, V> { final load:K->V; final keys:Array<K> = []; final vals:Array<V> = []; public var hits = 0; public function new(l) load = l; public function get(k:K):V { var i = keys.indexOf(k); if (i >= 0) { hits++; return vals[i]; } var v = load(k); keys.push(k); vals.push(v); return v; } }
class Main { static function main() {
	var l = new Linked<Int>().push(1).push(2).push(3); Sys.println([for (x in l) x]); l.reverse(); Sys.println([for (x in l) x].join(",")); Sys.println([for (s in l.map(x -> "n" + x)) s]); Sys.println(l.pop() + l.length); l.pop(); l.pop(); Sys.println(l.pop() == null);
	var sig = new Signal<String>(); var log = []; var off = sig.on(s -> log.push("a" + s)); sig.on(s -> log.push("b" + s)); sig.emit("1"); off(); sig.emit("2"); Sys.println(log);
	var c = new Cache((n:Int) -> n * n); Sys.println(c.get(4) + c.get(5) + c.get(4)); Sys.println(c.hits);
	var words = "the cat and the dog and the bird".split(" "); var freq = new Map<String, Int>(); for (w in words) freq[w] = (freq[w] ?? 0) + 1; var ks = [for (k in freq.keys()) k]; ks.sort((a, b) -> freq[b] != freq[a] ? freq[b] - freq[a] : (a < b ? -1 : 1)); Sys.println([for (k in ks) '$k=${freq[k]}'].join(" "));
	var grid = [for (y in 0...3) [for (x in 0...4) x * y]]; Sys.println(grid); Sys.println(Lambda.count(grid, r -> r[1] > 0)); Sys.println(Lambda.flatten(grid).filter(v -> v % 2 == 0).length);
	var o = {a: 1, b: {c: [1, 2]}}; o.b.c.push(3); var p = o; p.a++; Sys.println(o); for (f in Reflect.fields(o)) Sys.println(f);
} }
