/** A `Null<T>` in a map, in a method used as a value, in a copied array and in the function of an enum case. **/
class Part0 {
	static function getOr<K, V>(m:Map<K, Null<V>>, k:K, d:V):V { var v = m.get(k); return v == null ? d : v; }
		public static function run() {
		var m:Map<String, Null<String>> = ["a" => "1", "b" => null]; Sys.println(getOr(m, "a", "d") + getOr(m, "b", "d") + getOr(m, "c", "d"));
		var mi:Map<Int, Null<Int>> = [1 => 1, 2 => null]; Sys.println(getOr(mi, 1, 9) + getOr(mi, 2, 9) + getOr(mi, 3, 9));
	}
}
class Box<T> {
	public var hist:Array<Null<T>> = [];
	public function new() {}
	public function set(?v:T):Box<T> { hist.push(v); return this; }
}
class Part1 {
	static function mv<T>(b:Box<T>):Null<T>->Box<T> return b.set;
		public static function run() {
		var b = new Box<String>(); var f = mv(b); f("mv"); f(null); Sys.println(b.hist);
		var bi = new Box<Int>(); var fi = mv(bi); fi(1); fi(null); Sys.println(bi.hist);
	}
}
class Part2 {
	static function drop<T>(a:Array<T>):Array<T> { var out = []; for (x in a) { var n:Null<T> = x; if (n != null) out.push(n); } return out; }
	static function widen<T>(a:Array<T>):Array<Null<T>> { var out:Array<T> = [for (x in a) x]; var w:Array<Null<T>> = out.copy(); w.push(null); return w; }
		public static function run() {
		Sys.println(drop(["a", "b"])); Sys.println(drop([1, 2])); Sys.println(drop([[1], null]));
		Sys.println(widen(["a"])); Sys.println(widen([1]).length); Sys.println(widen([[1]]));
	}
}
enum Tree<T> { Leaf; Fn(f:Null<T>->String); }
class Part3 {
	static function show<T>(t:Tree<T>):String return switch t { case Leaf: "leaf"; case Fn(f): "fn" + f(null); }
		public static function run() {
		Sys.println(show(Fn((s:Null<String>) -> s == null ? "N" : s)));
		Sys.println(show(Fn((s:Null<Int>) -> s == null ? "N" : "" + s)));
	}
}
class Main {
	static function main() {
		Part0.run();
		Part1.run();
		Part2.run();
		Part3.run();
	}
}
