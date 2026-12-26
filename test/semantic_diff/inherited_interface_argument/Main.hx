// An interface as a type argument of the parent (haxe_rust-072t).
interface Shape { function area():Int; }
class Sq implements Shape { public var w:Int; public function new(w:Int) this.w = w; public function area():Int return w * w; }
class Big extends Sq { override public function area():Int return 100; }
class Pair<A, B> { public var a:A; public var b:B; public function new(a:A, b:B) { this.a = a; this.b = b; } public function flip():Pair<B, A> return new Pair(b, a); public function first():A return a; public function setA(v:A):A return a = v; }
class DI extends Pair<Shape, Sq> { public function new() super(new Sq(2), new Big(3)); public function own():Int return a.area() + b.area(); }
class Deep<T> extends Pair<T, Shape> { public function new(t:T) super(t, new Sq(5)); }
class Low extends Deep<Sq> { public function sum():Int return a.area() + b.area(); }
class Hold<T> { public var v:T; public function new(v:T) this.v = v; public function get():T return v; }
class HS extends Hold<Shape> {}
class Main { static function main() {
	var d = new DI(); Sys.println(d.own() + " " + d.a.area() + " " + d.b.area()); Sys.println(d.flip().b.area() + d.first().area());
	d.setA(new Sq(6)); d.b = new Sq(1); Sys.println(d.own()); d.a = d.b; Sys.println(d.a.area());
	var p:Pair<Shape, Sq> = d; Sys.println(p.a.area() + p.flip().a.area()); p.a = new Big(0); Sys.println(d.a.area());
	var l = new Low(new Sq(3)); Sys.println(l.sum() + l.flip().a.area()); l.a = new Big(1); Sys.println(l.a.area() + l.first().area());
	var plain = new Pair<Shape, Shape>(new Sq(7), new Big(8)); Sys.println(plain.a.area() + plain.flip().a.area());
	var h = new HS(new Sq(4)); Sys.println(h.v.area() + h.get().area()); var hold = new Hold<Shape>(new Sq(9)); Sys.println(hold.v.area() + hold.get().area());
} }
