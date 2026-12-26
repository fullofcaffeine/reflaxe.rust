class Box<T> { public var v:T; public function new(v:T) this.v = v; public function toString() return "Box " + v; }
enum Tree<T> { Two(a:Array<T>, m:Map<String, T>); In(b:Box<T>, next:Tree<T>); End; }
enum Outer<A, B> { Hold(t:Tree<A>, b:B); Fn(f:A->Box<B>); Empty; }
class Keeper<T> { var t:Tree<T>; public function new(t:Tree<T>) this.t = t; public function size():Int return Main.size(t); }
class Main {
	public static function size<T>(t:Tree<T>):Int return switch t { case Two(a, m): a.length + Lambda.count(m); case In(_, n): 1 + size(n); case End: 0; };
	static function wrap<A, B>(t:Tree<A>, b:B):Outer<A, B> return Hold(t, b);
	static function main() {
		var t = Two([1, 2], ["a" => 3]); Sys.println(size(t)); Sys.println(size(End));
		switch t { case Two(a, m): Sys.println(a[1] + m.get("a")); case _: }
		var s:Tree<String> = In(new Box("q"), Two(["q"], new Map())); Sys.println(size(s)); Sys.println(new Keeper(s).size());
		var o = wrap(s, 4); switch o { case Hold(x, b): Sys.println(size(x) + b); case _: }
		var f:Outer<Int, String> = Fn(i -> new Box("n" + i)); switch f { case Fn(g): Sys.println(g(3).v); case _: }
		Sys.println(Type.enumConstructor(o)); Sys.println(t == t);
	}
}
