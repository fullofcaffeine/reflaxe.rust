// Children that give the parent an interface with a type parameter of their own (haxe_rust-dkfu).
interface Shape { function area():Int; }
interface Store<K> { function get():K; }
class Sq implements Shape { var s:Int; public function new(s) this.s = s; public function area() return s * s; }
class Big extends Sq {}
class Plain { public var n = 1; public function new() {} }
class St<K> implements Store<K> { var k:K; public function new(k) this.k = k; public function get() return k; }
class Cell<T> { public var v:Null<T>; public function new(?v:T) this.v = v; public function or(d:T):T return v == null ? d : v; public function has() return v != null; public function take():Null<T> { var r = v; v = null; return r; } }
class Par<A> { var c:Cell<A>; public function new(a:Null<A>) c = new Cell(a); public function or(d:A):A return c.or(d); public function fresh(a:A):Cell<A> return new Cell(a); }
class PS extends Par<Shape> {} class PQ extends Par<Sq> {} class PP extends Par<Plain> {} class PSt extends Par<Store<Shape>> {} class PG<K> extends Par<Store<K>> {}
class Main {
	static function first<T>(a:Array<Null<T>>, d:T):T { for (x in a) if (x != null) return x; return d; }
	static function main() {
		var sq = new Sq(2); var big = new Big(3); var pl = new Plain();
		var c1 = new Cell<Shape>(); Sys.println(c1.has() + " " + c1.or(sq).area()); c1.v = big; Sys.println(c1.take().area() + " " + c1.has());
		var c2 = new Cell<Sq>(big); Sys.println(c2.or(sq).area() + " " + (c2.take() == big) + " " + c2.or(sq).area());
		var c3 = new Cell<Plain>(); Sys.println(c3.or(pl).n + " " + c3.has()); var c4 = new Cell<Store<Shape>>(new St<Shape>(sq)); Sys.println(c4.take().get().area());
		var c5 = new Cell<Array<Shape>>(); Sys.println(c5.or([sq]).length); var c6 = new Cell<String>("s"); Sys.println(c6.or("d")); var c7 = new Cell<Int->Int>(); Sys.println(c7.or(x -> x)(3));
		Sys.println(new PS(null).or(sq).area() + " " + new PS(big).or(sq).area() + " " + new PQ(null).or(big).area() + " " + new PP(null).or(pl).n + " " + new PS(null).fresh(big).or(sq).area());
		var st:Store<Shape> = new St<Shape>(big); Sys.println(new PSt(null).or(st).get().area() + " " + new PG<Int>(null).or(new St(5)).get() + " " + new PG<Shape>(new St<Shape>(sq)).or(st).get().area());
		Sys.println(first([null, sq, big], big).area() + " " + first([null], pl).n + " " + first([null, (big : Shape)], sq).area() + " " + first([null, st], st).get().area());
	}
}
