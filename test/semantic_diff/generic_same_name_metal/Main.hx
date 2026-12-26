interface Same<T> { function first(v:T):T; function pick<T>(a:T, b:T, second:Bool):T; }
class A<T> implements Same<T> {
	var own:T;
	public function new(own:T) this.own = own;
	public function same<T>(x:T):T return x;
	public function both<T, U>(x:T, y:U):Array<T> return [x, x];
	public function first(v:T):T return own;
	public function pick<T>(a:T, b:T, second:Bool):T return second ? b : a;
	public function text<T>(x:T):String return Std.string(x) + (x == null);
	public function maybe<T>(x:Null<T>, other:T):T { var all:Array<Null<T>> = [x, null]; return all[0] == null ? other : all[0]; }
	public function later<T>(x:T):Void->T { var f = () -> x; return f; }
	public static function make<T>(v:T):A<T> return new A(v);
	public function get():T return own;
}
class Kid<T1, T> extends A<T1> {
	public var extra:T;
	public function new(own:T1, extra:T) { super(own); this.extra = extra; }
	override public function same<T>(x:T):T { var again = super.same(x); return again; }
}
class Child<U> extends A<Array<U>> { public function new(u:U) super([u]); }
class Swap<K> { public function new() {} public function twice<T>(x:T):Array<T> return [x, x]; }
class Late<T> extends Swap<T> { var t:Null<T>; public function new(t:T) { super(); this.t = t; } public function kept():Null<T> return t; }
class Main {
	static function main() {
		var a = new A(1);
		Sys.println(a.same("s") + a.get()); Sys.println(a.both("x", 2).join("-")); Sys.println(A.make("m").same(3) + 1);
		Sys.println(a.pick("a", "b", true) + a.first(5)); Sys.println(a.text("t") + a.text(4));
		Sys.println(a.maybe((null : Null<String>), "other") + a.maybe(7, 8)); Sys.println(a.later("later")());
		var i:Same<Int> = a; Sys.println(i.pick(1.5, 2.5, false) + i.first(1));
		var k = new Kid(2, "extra"); Sys.println(k.same("k") + k.extra + k.get() + k.both(true, 1).length); Sys.println(k.pick("p", "q", false));
		var c = new Child("u"); Sys.println(c.same(9) + c.get()[0]);
		var l = new Late(3); Sys.println(l.twice("z").join("") + l.kept());
	}
}
