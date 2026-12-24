// Array reads, searches and copies in generic functions, also through generic callers.
class Pt { public var x:Int; public function new(x) this.x = x; }
class Bag<T> {
	var items:Array<T> = [];
	public function new() {}
	public function add(i:T):Bag<T> { if (!items.contains(i)) items.push(i); return this; }
	public function drop(i:T):Bool return items.remove(i);
	public function size() return items.length;
}
class Main {
	static function first<T>(a:Array<T>):T return a[0];
	static function viaFirst<T>(a:Array<T>):T return first(a);
	static function last<T>(a:Array<T>):T { var found = a[0]; for (x in a) found = x; return found; }
	static function viaLast<T>(a:Array<T>):T { var r = last(a); return r; }
	static function kept<T>(a:Array<T>, keep:T->Bool):Array<T> return a.filter(keep);
	static function viaKept<T>(a:Array<T>, keep:T->Bool):Int return kept(a, keep).length;
	static function sorted<T>(a:Array<T>, by:T->T->Int):Array<T> { var c = a.copy(); c.sort(by); return c; }
	static function top<T>(a:Array<T>, by:T->T->Int):T return sorted(a, by)[0];
	static function at<T>(a:Array<T>, x:T):Int return a.indexOf(x);
	static function has<T>(a:Array<T>, x:T):Bool return at(a, x) >= 0 && a.contains(x);
	static function without<T>(a:Array<T>, x:T):Array<T> { var c = a.copy(); while (c.remove(x)) {} return c; }
	static function pick<T>(v:Null<T>, w:T):T return v == null ? w : v;
	static function main() {
		Sys.println(viaFirst([3, 4]) + viaLast([3, 4])); Sys.println(viaFirst(["a"]) + viaLast(["b", "c"]));
		Sys.println(viaKept([1, 2, 3], x -> x > 1)); Sys.println(top([3, 1, 2], (a, b) -> a - b));
		var p = new Pt(1); var q = new Pt(1);
		Sys.println([has([p], p), has([p], q), has(["a"], "a"), has([1.5], 2.5)]);
		Sys.println(without([1, 2, 1], 1)); Sys.println(without([p, q, p], p).length);
		Sys.println(new Bag<Pt>().add(p).add(q).add(p).size()); Sys.println(new Bag<String>().add("x").drop("x"));
		Sys.println(pick(null, "x") + pick("y", "x") + pick(null, 1) + pick(2, 1));
	}
}
