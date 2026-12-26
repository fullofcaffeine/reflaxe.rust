class Box<T> { public var v:T; public function new(v:T) { this.v = v; } public function toString() return "Box(" + Std.string(v) + ")"; }
enum Wrap<T> { One(b:Box<T>); Two(m:Map<String, T>); Zero; }
enum Outer<T> { In(w:Wrap<T>); Fn(f:T->T); Rec(o:Outer<T>, b:Box<T>); }
enum Plain<T> { Val(v:T); }
class Hold<T> {
	public var at:T;
	public function new() {}
}
class Keep<T> {
	public var w:Wrap<T>;
	public var all:Array<Wrap<T>> = [];
	public function new(w:Wrap<T>) { this.w = w; all.push(w); }
	public function peek():Null<T> return switch (w) { case One(b): b.v; case Two(m): m.get("k"); case Zero: null; }
}
class Main {
	static function unwrap<T>(w:Wrap<T>, d:T):T return switch (w) { case One(b): b.v; case Two(m): m.exists("k") ? m.get("k") : d; case Zero: d; }
	static function count<T>(o:Outer<T>):Int return switch (o) { case In(_): 1; case Fn(_): 2; case Rec(i, _): 3 + count(i); }
	static function make<T>(v:T):Wrap<T> return One(new Box(v));
	static function both<T>(w:Wrap<T>):Array<Wrap<T>> return [w, w];
	static function plain<T>(p:Plain<T>):T return switch (p) { case Val(v): v; }
	static function nest<T>(v:T):Plain<Wrap<T>> return Val(make(v));
	static function main() {
		Sys.println(unwrap(make(3), 0));
		Sys.println(unwrap(Two(["k" => "v"]), "d"));
		Sys.println(unwrap(Zero, 1.5));
		Sys.println(count(Rec(In(Zero), new Box(1))));
		Sys.println(count(Fn((x:String) -> x)));
		Sys.println(both(make("s")).length);
		Sys.println(make(2));
		Sys.println(plain(nest(true)));
		var k = new Keep(make(7)); Sys.println(k.peek()); Sys.println(k.all.length);
		var k2 = new Keep<String>(Zero); Sys.println(k2.peek());
		var n:Null<Wrap<Int>> = null; Sys.println(n == null); n = make(1); Sys.println(n);
		var d:Dynamic = make(4); Sys.println(d); // dynamic-usage-guard: allow the test prints an untyped enum value
		var arr:Array<Outer<Int>> = [In(make(1)), Fn(x -> x + 1)];
		for (a in arr) Sys.println(switch (a) { case Fn(f): f(1); case In(w): unwrap(w, 0); case _: -1; });
		Sys.println(Type.enumEq(Val(1), Val(1)));
	}
}
