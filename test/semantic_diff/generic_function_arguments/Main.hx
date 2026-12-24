class Base { public function new() {} public function who() return "base"; }
class Sub extends Base { override public function who() return "sub"; }
class Fmt<T> {
	var f:T->String;
	var v:T;
	public function new(v:T, f:T->String) { this.v = v; this.f = f; }
	public function run():String return f(v);
	public function with(g:T->String):Fmt<T> return new Fmt(v, g);
	public function set(g:T->String):Void f = g;
}
typedef Conv<A> = A->String;
/** A generic class whose methods pass their own `T` on. **/
class Wrap<T> {
	var v:T;
	public function new(v:T) this.v = v;
	public function show():String return Main.conv(v, Main.show);
	public static function make<U>(v:U, f:U->String):Fmt<U> return new Fmt(v, f);
}

/** A function with wider arguments than a generic class or function asks for (haxe_rust-p906). **/
class Main {
	public static function show(x:Dynamic):String return "d" + Std.string(x); // dynamic-usage-guard: allow the test passes a function that takes any value
	static function whoB(b:Base):String return b.who();
	static function fl(x:Float):String return "f" + x;
	static function sel<T>(c:Bool, a:T->String, b:T->String):T->String return c ? a : b;
	public static function conv<A>(v:A, c:Conv<A>):String return c(v);
	static function opt<T>(v:T, ?f:T->String):String return f == null ? "none" : f(v);
	static function arr<T>(v:Array<T>, f:Array<T>->String):String return f(v);
		static function outer<T>(x:T):String return conv(x, show);
	static function main() {
		Sys.println(outer(3) + outer("s") + new Wrap(7).show() + Wrap.make(4, x -> "i" + x).run());
		Sys.println(new Fmt(1, show).run() + new Fmt(new Sub(), whoB).run() + new Fmt(2, fl).run());
		Sys.println(new Fmt(3, x -> "i" + x).with(show).run());
		var f = new Fmt(new Sub(), s -> "s" + s.who());
		f.set(whoB);
		Sys.println(f.run());
		Sys.println(sel(true, show, fl)(5));
		Sys.println(conv(6, show));
		Sys.println(conv(new Sub(), whoB));
		Sys.println(opt(7, show));
		Sys.println(opt(new Sub(), whoB));
	}
}
