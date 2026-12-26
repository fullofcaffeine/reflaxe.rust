class Opt<T> { public final v:Null<T>; public function new(v:Null<T>) this.v = v; public function map<R>(f:T->Null<R>):Opt<R> return new Opt(v == null ? null : f(v)); public function all():Array<Null<T>> return [v]; public static function seq<T>(os:Array<Opt<T>>):Opt<Array<Null<T>>> { var r:Array<Null<T>> = []; for (o in os) r.push(o.v); return new Opt(r); } }
class Main {
	static function wrap<T>(x:T):Opt<T> return new Opt(x);
	static function nest<U>(x:Null<U>):Opt<Null<U>> return wrap(x);
	static function thrice<U>(a:Array<Array<Null<U>>>):Int { var n = 0; for (r in a) for (x in r) if (x == null) n++; return n; }
	static function gather<U>(...xs:Null<U>):Array<Null<U>> return xs.toArray();
	static function main() {
		Sys.println(new Opt("a").map(s -> s + "b").all()); Sys.println(new Opt("a").map(s -> s.length).all()); Sys.println(new Opt<String>(null).map(s -> s).all());
		Sys.println(Opt.seq([new Opt("x"), new Opt(null)]).v); Sys.println(Opt.seq([new Opt(1), new Opt(null)]).v);
		Sys.println(nest("n").v); Sys.println(nest(3).all()); Sys.println(thrice([["a", null], [null]]) + thrice([[1], [null]])); Sys.println(gather("a", null)); Sys.println(gather(1, null));
		var d:Dynamic = Opt.seq([new Opt("dyn")]).v; var back:Array<Null<String>> = d; Sys.println(back[0] + back.length); // dynamic-usage-guard: allow the test reads an array back
	}
}
