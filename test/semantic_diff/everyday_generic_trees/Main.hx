// A linked list, a binary tree and a trie written with generic classes, recursion and iterators.
class Node<T> { public var value:T; public var next:Null<Node<T>>; public function new(v:T, ?n:Node<T>) { value = v; next = n; } }
class Chain<T> {
	var head:Null<Node<T>>; public var length(default, null) = 0;
	public function new(?items:Iterable<T>) if (items != null) for (i in items) add(i);
	public function add(v:T):Chain<T> { var n = new Node(v); if (head == null) head = n; else { var c = head; while (c.next != null) c = c.next; c.next = n; } length++; return this; }
	public function reverse() { var prev:Null<Node<T>> = null, c = head; while (c != null) { var n = c.next; c.next = prev; prev = c; c = n; } head = prev; return this; }
	public function iterator():Iterator<T> { var c = head; return {hasNext: () -> c != null, next: () -> { var v = c.value; c = c.next; v; }}; }
	public function map<U>(f:T->U):Chain<U> { var out = new Chain<U>(); for (v in this) out.add(f(v)); return out; }
	public function fold<A>(f:(A, T) -> A, start:A):A { var a = start; for (v in this) a = f(a, v); return a; }
	public function toString() return "(" + [for (v in this) Std.string(v)].join(" ") + ")";
}
enum Tree<K, V> { Leaf; Branch(left:Tree<K, V>, key:K, value:V, right:Tree<K, V>); }
class TreeMap<K, V> {
	var root:Tree<K, V> = Leaf; final compare:(K, K) -> Int;
	public function new(compare) this.compare = compare;
	public function set(k:K, v:V) root = insert(root, k, v);
	function insert(t:Tree<K, V>, k:K, v:V):Tree<K, V> return switch t { case Leaf: Branch(Leaf, k, v, Leaf); case Branch(l, key, value, r): var c = compare(k, key); c < 0 ? Branch(insert(l, k, v), key, value, r) : c > 0 ? Branch(l, key, value, insert(r, k, v)) : Branch(l, k, v, r); }
	public function get(k:K):Null<V> { var t = root; while (true) switch t { case Leaf: return null; case Branch(l, key, value, r): var c = compare(k, key); if (c == 0) return value; t = c < 0 ? l : r; } }
	public function depth() { function go(t:Tree<K, V>):Int return switch t { case Leaf: 0; case Branch(l, _, _, r): 1 + Std.int(Math.max(go(l), go(r))); } return go(root); }
	public function each(f:(K, V) -> Void) { function go(t:Tree<K, V>) switch t { case Leaf: case Branch(l, k, v, r): go(l); f(k, v); go(r); } go(root); }
}
class Trie { final kids = new Map<Int, Trie>(); var word = false; public function new() {}
	public function add(s:String) { var t = this; for (i in 0...s.length) { var c = s.charCodeAt(i); if (!t.kids.exists(c)) t.kids[c] = new Trie(); t = t.kids[c]; } t.word = true; return this; }
	public function starting(p:String):Array<String> { var t = this; for (i in 0...p.length) { t = t.kids[p.charCodeAt(i)]; if (t == null) return []; } var out = []; t.collect(p, out); return out; }
	function collect(p:String, out:Array<String>) { if (word) out.push(p); var ks = [for (k in kids.keys()) k]; ks.sort((a, b) -> a - b); for (k in ks) kids[k].collect(p + String.fromCharCode(k), out); } }
class Main { static function main() {
	var c = new Chain([3, 1, 2]); Sys.println(c + " " + c.length); Sys.println(c.reverse().map(n -> "n" + n).toString()); Sys.println(c.fold((a, n) -> a * 10 + n, 0)); Sys.println(new Chain<String>().toString());
	var t = new TreeMap<String, Int>((a, b) -> a < b ? -1 : a > b ? 1 : 0); for (w in "to be or not to be that is".split(" ")) t.set(w, (t.get(w) ?? 0) + 1); t.each((k, v) -> Sys.print(k + v + " ")); Sys.println(t.depth()); Sys.println(t.get("zz") == null);
	var trie = new Trie().add("car").add("cart").add("cat").add("dog"); Sys.println(trie.starting("ca")); Sys.println(trie.starting("x").length); } }
