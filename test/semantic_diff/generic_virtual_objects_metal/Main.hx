interface Node { function tell<R>(v:R):String; }
class Leaf<T> implements Node { public var v:T; public function new(v:T) this.v = v; public function tell<R>(x:R):String return "leaf " + Std.string(v) + " " + Std.string(x); }
// Objects made in generic code: their Rust type follows from the types given to `H`.
class Holder<H> { public final n:Node; public final l:Node; public function new(h:H) { n = new Leaf<Null<H>>(h); l = new Leaf([h]); } }
class Factory { public static function wrap<K>(k:K):Node return new Leaf(k); public static function twice<K>(k:K):Node return wrap([k, k]); }
// Asks more of its type than the interface says.
interface Conv<T> { function mix<R>(v:T, r:R):Array<String>; }
class AnyConv<X> implements Conv<X> { final d:X; public function new(d:X) this.d = d; public function mix<R>(v:X, r:R) return [Std.string(v), Std.string(d), Std.string(r)]; }
class NumConv implements Conv<Int> { public function new() {} public function mix<R>(v:Int, r:R) return [Std.string(v + 1), Std.string(r)]; }
class Len { public final s:String; public function new(s:String) this.s = s; public function size():Int return s.length; }
class Base { public function new() {} public function first<U>(u:Array<U>):Null<U> return u.length > 0 ? u[0] : null; }
class Sub extends Base { public function new() super(); override public function first<U>(u:Array<U>):Null<U> return u.length > 1 ? u[1] : super.first(u); }
class Main { static function main() {
	var ns:Array<Node> = [new Leaf(1.5), new Leaf<Null<Float>>(null), new Leaf<Null<Float>>(2.5), new Holder("s").n, new Holder("s").l, new Holder(3).n, Factory.twice(true)];
	for (n in ns) Sys.println(n.tell(1));
	var c:Conv<Int> = new AnyConv(5); Sys.println(c.mix(4, true)); c = new NumConv(); Sys.println(c.mix(4, "x"));
	var t:Conv<String> = new AnyConv("d"); Sys.println(t.mix("v", 1.5));
	for (b in [new Base(), new Sub()]) {
		Sys.println("x" + b.first(["q", "r"])); Sys.println(b.first([new Len("abc"), new Len("de")]).size()); Sys.println(b.first([4, 5]) + 1);
		var none:Array<Int> = []; Sys.println(b.first(none) == null); var words:Array<Len> = []; Sys.println(b.first(words) == null);
	}
} }
