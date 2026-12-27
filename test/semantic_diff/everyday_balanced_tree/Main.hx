class Node<K, V> { public var key:K; public var value:V; public var left:Null<Node<K, V>>; public var right:Null<Node<K, V>>; public var height = 1;
	public function new(key:K, value:V) { this.key = key; this.value = value; } }
class Tree<K, V> {
	var root:Null<Node<K, V>>; final compare:(K, K)->Int; public var size(default, null) = 0;
	public function new(compare:(K, K)->Int) this.compare = compare;
	public function set(key:K, value:V):V { root = insert(root, key, value); return value; }
	public function get(key:K):Null<V> { var at = root; while (at != null) { var c = compare(key, at.key); if (c == 0) return at.value; at = c < 0 ? at.left : at.right; } return null; }
	static inline function high<A, B>(n:Null<Node<A, B>>):Int return n == null ? 0 : n.height;
	function fix(n:Node<K, V>):Node<K, V> { n.height = 1 + Std.int(Math.max(high(n.left), high(n.right))); return n; }
	function turnRight(n:Node<K, V>):Node<K, V> { var l = n.left; n.left = l.right; l.right = n; fix(n); return fix(l); }
	function turnLeft(n:Node<K, V>):Node<K, V> { var r = n.right; n.right = r.left; r.left = n; fix(n); return fix(r); }
	function insert(n:Null<Node<K, V>>, key:K, value:V):Node<K, V> {
		if (n == null) { size++; return new Node(key, value); }
		var c = compare(key, n.key);
		if (c == 0) { n.value = value; return n; }
		if (c < 0) n.left = insert(n.left, key, value); else n.right = insert(n.right, key, value);
		fix(n);
		var balance = high(n.left) - high(n.right);
		if (balance > 1) { if (compare(key, n.left.key) > 0) n.left = turnLeft(n.left); return turnRight(n); }
		if (balance < -1) { if (compare(key, n.right.key) < 0) n.right = turnRight(n.right); return turnLeft(n); }
		return n;
	}
	public function iterator():Iterator<{key:K, value:V}> {
		var stack:Array<Node<K, V>> = []; var at = root;
		function push() while (at != null) { stack.push(at); at = at.left; }
		push();
		return { hasNext: () -> stack.length > 0, next: () -> { var n = stack.pop(); at = n.right; push(); return {key: n.key, value: n.value}; } };
	}
	public function depth():Int return high(root);
	public function fold<A>(f:(A, K, V)->A, start:A):A { for (e in this) start = f(start, e.key, e.value); return start; }
}
abstract Version(Array<Int>) { public inline function new(parts) this = parts;
	@:from public static function parse(text:String):Version return new Version([for (p in text.split(".")) Std.parseInt(p) ?? 0]);
	@:to public function toString():String return this.join(".");
	public static function order(a:Version, b:Version):Int { for (i in 0...3) { var d = a.part(i) - b.part(i); if (d != 0) return d; } return 0; }
	public inline function part(i:Int):Int return i < this.length ? this[i] : 0;
	@:op(A > B) static function above(a:Version, b:Version):Bool return order(a, b) > 0; }
class Main {
	static function main() {
		var words = new Tree<String, Array<Int>>(Reflect.compare);
		for (i => word in "the cat and the dog and the bird saw a cat".split(" ")) { var at = words.get(word); if (at == null) words.set(word, [i]); else at.push(i); }
		for (entry in words) Sys.println(entry.key + " " + entry.value);
		Sys.println(words.size + " " + words.depth() + " " + words.get("fox") + " " + words.fold((sum, word, at) -> sum + word.length * at.length, 0));
		var numbers = new Tree<Int, Null<Float>>((a, b) -> b - a);
		for (i in 0...20) numbers.set((i * 7) % 20, i % 5 == 0 ? null : i / 2);
		Sys.println([for (e in numbers) if (e.value != null) e.key].join(",") + " " + numbers.depth() + " " + numbers.get(0) + " " + numbers.get(7));
		var releases = new Tree<Version, String>(Version.order);
		for (v in ["1.10.2", "1.9", "2.0.x", "1.9.0"]) releases.set(v, "release " + v);
		for (r in releases) Sys.println((r.key : String) + " = " + r.value);
		Sys.println(("1.10" : Version) > "1.9.9");
	}
}
