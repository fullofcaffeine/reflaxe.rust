// Super calls whose parameters mention the parent's type parameter, also through two levels.
class Base<T> { public var cur:Null<T>; public var log:Array<T> = []; public function new(?v:T) { cur = v; }
	public function give(v:Null<T>, ?n:Int):Void { cur = v; if (v != null) log.push(v); }
	public function all(vs:Array<T>, f:T->String):String return vs.map(f).join("|"); }
class Mid<U> extends Base<U> { public var seen = 0;
	override public function give(v:Null<U>, ?n:Int):Void { seen++; super.give(v, n); }
	override public function all(vs:Array<U>, f:U->String):String return "<" + super.all(vs, f) + ">"; }
class Pair<A, B> extends Mid<B> { public var a:A; public function new(a:A, ?b:B) { super(b); this.a = a; }
	override public function give(v:Null<B>, ?n:Int):Void super.give(v, n); }
class StrLeaf extends Mid<String> { override public function give(v:Null<String>, ?n:Int):Void super.give(v == null ? null : v + "!", n); }
class IntLeaf extends Pair<String, Int> { override public function give(v:Null<Int>, ?n:Int):Void { super.give(v); super.give(n); } }
class Main { static function main() {
	var s = new StrLeaf(); s.give("hey"); Sys.println(s.cur + " " + s.seen); s.give(null); Sys.println(s.cur + " " + s.seen + s.log); Sys.println(s.all(["a", "b"], x -> x + x));
	var i = new IntLeaf("k", 5); Sys.println(i.cur + i.a); i.give(3); Sys.println(i.cur + " " + i.seen); i.give(1, 7); Sys.println(i.cur + " " + i.log + i.all([1, 2], x -> "" + (x + 1)));
	var b:Base<Int> = i; b.give(9, 10); Sys.println(b.cur); var p = new Pair("x", 2.5); p.give(null); Sys.println(p.cur + p.a);
} }
