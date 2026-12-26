class Base<T> { public var value:T; public function new(v:T) value = v; public function set(v:T):T { var old = value; value = v; return old; } public function or(v:Null<T>, d:T):T return v == null ? d : v; public function all(a:Array<T>):Int return a.length; public function each(f:T->String):String return f(value); }
class Leaf extends Base<Null<Int>> { public function new(v:Null<Int>) super(v); }
class Leaf2 extends Leaf { public function new() super(4); }
class Texts extends Base<String> { public function new(v:String) super(v); }
class Texts2 extends Texts { public function new() super("two"); override public function set(v:String):String return "own " + super.set(v); }
class A<T, U> { public var t:T; public var u:U; public function new(t:T, u:U) { this.t = t; this.u = u; } public function put(t:T, u:U):A<T, U> { this.t = t; this.u = u; return this; } }
class B<U> extends A<Null<Int>, U> {} class C extends B<String> { public function new() super(1, "c"); } class D extends C {}
class Pt { public var x:Int; public function new(x:Int) this.x = x; }
class Pts extends Base<Pt> { public function new(v:Pt) super(v); } class Pts2 extends Pts {}
class Main { static function main() {
	var l = new Leaf(3); Sys.println(l.set(null)); Sys.println(l.value); Sys.println(l.set(5)); var n:Null<Int> = null; Sys.println(l.set(n)); Sys.println(l.value); n = 9; l.set(n); Sys.println(l.value); Sys.println(l.all([1, null]));
	var l2 = new Leaf2(); Sys.println(l2.set(null)); Sys.println(l2.value);
	var t:Texts = new Texts2(); Sys.println(t.set("x") + t.or(null, "d") + t.or("e", "d") + t.all(["q"])); Sys.println(t.set(null)); Sys.println(t.value);
	var d:C = new D(); d.put(null, "x").put(2, "y"); Sys.println(d.t + d.u); d.put(null, null); Sys.println(d.t + " " + d.u); var b:B<String> = d; b.put(7, "b"); Sys.println(d.t + b.u);
	var p:Pts = new Pts2(new Pt(1)); Sys.println(p.set(new Pt(2)).x + p.or(null, new Pt(5)).x); p.set(null); Sys.println(p.value == null);
	var ps:Base<Null<Int>> = l; ps.set(null); Sys.println(l.value); Sys.println(l.each(v -> "v" + v));
} }
