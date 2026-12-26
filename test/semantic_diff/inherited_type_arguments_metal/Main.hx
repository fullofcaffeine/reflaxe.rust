// A child of Pair<Null<K>, K>, and other type arguments of a parent (haxe_rust-h26m).
interface Shape { function area():Int; }
class Sq implements Shape { public var w:Int; public function new(w:Int) this.w = w; public function area():Int return w * w; }
class Box<X> { public var x:X; public var note:String; public function new(x:X, note:String = "box") { this.x = x; this.note = note; } }
class Opt<X> { public var x:Null<X>; public var n:Int; public function new(?x:X, n:Int = 7) { this.x = x; this.n = n; } }
class Pair<A, B> {
	public var a:A; public var b:B; public var tag:String;
	public function new(a:A, b:B, ?tag:String = "t") { this.a = a; this.b = b; this.tag = tag; }
	public function flip():Pair<B, A> return new Pair(b, a);
	public function same():Pair<A, B> return new Pair(a, b, tag + "s");
	public function twice():Pair<A, A> return new Pair(a, a, "d");
	public function box():Box<A> return new Box(a);
	public function boxes():Box<Array<B>> return new Box([b, b], "many");
	public function fn():Box<A->B> return new Box(x -> b);
	public function rec():Box<{x:A, y:B}> return new Box({x: a, y: b});
	public function opt():Opt<B> return new Opt();
	public function opt2():Opt<A> return new Opt(a);
	public function opt3():Opt<Array<A>> return new Opt([a], 9);
	public function half():Pair<Float, B> return new Pair<Float, B>(1, b);
}
class D<K> extends Pair<Array<K>, K> { public function new(k:K) super([k], k); }
class DF extends Pair<Float, Int> { public function new() super(1.5, 2); }
class DI extends Pair<Shape, Sq> { public function new() super(new Sq(2), new Sq(3)); }
class DFn extends Pair<Int->Int, String> { public function new() super(x -> x + 1, "fn"); }
class DR extends Pair<{x:Int}, Array<{x:Int}>> { public function new() super({x: 1}, [{x: 2}]); }
class T3<J> extends D<Array<J>> { public function new(j:J) super([j]); }
class T4 extends T3<Int> { public function new() super(4); }
class DN<K> extends Pair<Null<K>, K> { public function new(k:K) super(null, k); }
class Main {
	static function s(x:Dynamic):String return Std.string(x); // dynamic-usage-guard: allow Std.string takes any value
	static function show<A, B>(name:String, p:Pair<A, B>):Void {
		var f = p.flip(); var o = p.opt(); var o2 = p.opt2(); var o3 = p.opt3(); var h = p.half();
		Sys.println(name + " " + [s(f.a), s(f.b), f.tag, s(f.flip().a), s(p.same().b), p.same().tag, s(p.twice().b), p.twice().tag, s(p.box().x), p.box().note, s(p.boxes().x), p.boxes().note, s(p.rec().x.y),
			s(o.x), s(o.n), s(o2.x), s(o2.n), s(o3.x), s(o3.n), s(h.a), s(h.b)].join(" "));
	}
	static function main() {
		show("plain", new Pair(1, "x")); show("d", new D(5)); show("ds", new D("k")); show("t3", new T3(true)); show("t4", new T4()); show("dn", new DN(6));
		var df = new DF(); show("df", df); Sys.println(s(df.flip().b + 0.25) + s(df.twice().b * 2) + s(df.half().a + df.fn().x(1.0)));
		var di = new DI(); Sys.println(di.flip().a.area() + " " + di.flip().b.area() + " " + di.twice().b.area() + di.box().x.area() + di.boxes().x.length + di.rec().x.x.area() + di.opt2().x.area() + s(di.opt().x) + di.fn().x(di.a).area());
		var dfn = new DFn(); Sys.println(dfn.flip().b(1) + dfn.flip().a + dfn.twice().b(2) + dfn.box().x(3) + dfn.boxes().x + dfn.fn().x(dfn.a) + dfn.rec().x.x(4) + dfn.opt2().x(5));
		var dr = new DR(); Sys.println(dr.flip().a[0].x + dr.flip().b.x + dr.twice().b.x + dr.box().x.x + dr.boxes().x[1][0].x + dr.rec().x.y[0].x + dr.opt2().x.x + dr.opt3().x[0].x);
		var t4 = new T4(); Sys.println(s(t4.flip().a) + s(t4.flip().b) + s(t4.box().x) + s(t4.opt3().x));
	}
}
