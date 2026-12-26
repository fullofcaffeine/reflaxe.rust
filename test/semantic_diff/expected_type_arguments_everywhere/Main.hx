enum Result<T> { Ok(v:T); Err(m:String); }
enum Pair<A, B> { Two(a:A, b:B); One(a:A); }
class P { public var n:Int; public function new(n:Int) this.n = n; public function toString() return "P" + n; public function twice():Int return n * 2; }
class Q extends P { public function new(n:Int) super(n); override public function twice():Int return n * 3; }
interface Named { var name:String; function hello():String; }
class N implements Named { public var name:String; public function new(s:String) name = s; public function hello() return "hi " + name; }
class Cell<T> { public var v:T; public function new(v:T) this.v = v; public function get():T return v; public function map<R>(f:T->R):Cell<R> return new Cell(f(v)); public function toString() return "Cell(" + Std.string(v) + ")"; }
class R { public static function ok<T>(v:T):Result<T> return Ok(v); public static function wrap<T>(v:T):Cell<T> return new Cell(v); public static function two<A, B>(a:A, b:B):Pair<A, B> return Two(a, b); }
class Main {
	static function show<T>(x:T):String return Std.string(Ok(x)) + "/" + Std.string(Two(x, [x])) + "/" + Std.string(One(x)) == "" ? "" : Std.string(Ok(x)) + Std.string(Two(x, 1));
	static function inExpr<T>(x:T, y:T):String { var a = [Ok(x), Err("e"), Ok(y)]; return a.map(r -> switch r { case Ok(v): "ok" + Std.string(v); case Err(m): m; }).join(",") + Std.string(a.length > 2 ? Ok(y) : Err("z")); }
	static function twice<C:P>(c:Null<C>):Int return c == null ? -1 : c.twice();
	static function nm<C:Named>(c:Null<C>, s:String):String { if (c == null) return "none"; c.name = c.name + s; return c.hello() + c.name.length; }
	static function pass<C:P>(c:Null<C>):String return desc(c);
	static function desc(p:Null<P>):String return p == null ? "nullP" : "P:" + p.n;
	static function first<C:P>(cs:Array<C>):Null<C> return cs.length == 0 ? null : cs[0];
	static function chain<C:P>(cs:Array<C>):Int { var f = first(cs); return twice(f) + (f == null ? 0 : f.n); }
	static function cellText<T>(x:T):String return new Cell(x).toString() + new Cell([x]).get().length + R.wrap(x).map(v -> [v, v]).get().length;
	static function cellOf<T>(x:T):Cell<Cell<T>> return new Cell(new Cell(x));
	static function expOk(n:Null<Int>):Result<Int> return R.ok(n);
	static function expCell(n:Null<Int>):Cell<Int> return new Cell(n);
	static function expS(n:Null<String>):Result<String> return R.ok(n);
	static function expF(n:Null<Float>):Cell<Float> return R.wrap(n);
	static function expB(n:Null<Bool>):Result<Bool> return n == null ? Err("nob") : R.ok(n);
	static function expTwo(a:Null<Int>, b:Null<Float>):Pair<Int, Float> return R.two(a, b);
	static function main() {
		Sys.println(show("s")); Sys.println(show(1)); Sys.println(show(new P(1))); Sys.println(show(1.5));
		Sys.println(inExpr("a", "b")); Sys.println(inExpr(1, 2)); Sys.println(inExpr(new P(1), new Q(2))); Sys.println(inExpr([1], [2]));
		Sys.println(twice(new P(2))); Sys.println(twice(new Q(2))); Sys.println(twice((null : Null<Q>))); Sys.println(nm(new N("a"), "b")); Sys.println(nm((null : Null<N>), "b"));
		Sys.println(pass(new Q(3))); Sys.println(pass((null : Null<P>))); Sys.println(chain([new Q(4)])); Sys.println(chain(([] : Array<P>)));
		Sys.println(cellText("s")); Sys.println(cellText(1)); Sys.println(cellText(new P(1))); Sys.println(cellOf("s").get().get()); Sys.println(cellOf(2).get().get() + 1); Sys.println(cellOf(new Q(2)).get());
		Sys.println(expOk(3)); Sys.println(expCell(4).get() + 1); Sys.println(expS("s")); Sys.println(expF(1.5).get() + 1); Sys.println(expB(true)); Sys.println(expB(null)); Sys.println(expTwo(1, 2.5));
		var n:Null<Int> = 5; var r:Result<Int> = R.ok(n); Sys.println(r); var c:Cell<Int> = new Cell(n); Sys.println(c.get() * 2); var rs:Array<Result<Int>> = [R.ok(n), Ok(n), Err("x")]; Sys.println(rs);
		var f:Null<Float> = 2.5; var cf:Cell<Float> = R.wrap(f); Sys.println(cf.get() + 0.5); var m:Map<String, Result<Int>> = ["a" => R.ok(n)]; Sys.println(m.get("a"));
		function use(r:Result<Int>):String return switch r { case Ok(v): "v" + (v + 1); case Err(e): e; }; Sys.println(use(R.ok(n))); Sys.println(use(Ok(n)));
	}
}
