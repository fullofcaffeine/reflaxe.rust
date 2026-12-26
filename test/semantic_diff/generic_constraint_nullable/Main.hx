interface Named { function name():String; }
class A implements Named { public var id:Int = 3; public function new() {} public function name():String return "A"; }
class B extends A { override public function name():String return "B" + id; }
class Main {
	static function raw<R:Named>(a:Null<R>):String return a.name();
	static function nul<R:Named>(a:Null<R>):String return a == null ? "none" : a.name();
	static function field<R:A>(a:Null<R>):Int return a == null ? 0 : a.id;
	static function opt<R:A>(?a:R):String { if (a == null) return "no"; a.id = 9; return a.name(); }
	static function first<R:Named>(l:Array<R>):Null<R> return l.length > 0 ? l[0] : null;
	static function pass<R:Named>(a:Null<R>):Null<R> { if (a != null) Sys.println(a.name()); return a; }
	static function take(n:Named):String return n == null ? "null" : n.name(); static function takeNull(n:Null<A>):Int return n == null ? -1 : n.id; static function through<R:A>(a:Null<R>):String return take(a) + takeNull(a);
	static function main() { Sys.println(through(new B())); Sys.println(through((null : Null<A>))); try Sys.println(raw((null : Null<A>))) catch (e:Dynamic) Sys.println("caught"); // dynamic-usage-guard: allow any null error
		Sys.println(nul(new A())); Sys.println(nul((null : Null<A>))); Sys.println(field(new B())); Sys.println(opt(new B())); Sys.println(opt((null : A)));
		var f = first([new B()]); Sys.println(f == null ? "-" : f.name()); var e:Array<A> = []; Sys.println(first(e) == null); Sys.println(pass(new A()) != null);
	}
}
