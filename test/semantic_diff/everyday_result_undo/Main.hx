// Result and lazy values, custom iterators, undo with closures, variance of functions.
enum Result<T, E> { Ok(v:T); Err(e:E); }
class Results {
	public static function map<T, E, R>(r:Result<T, E>, f:T->R):Result<R, E> return switch r { case Ok(v): Ok(f(v)); case Err(e): Err(e); };
	public static function then<T, E, R>(r:Result<T, E>, f:T->Result<R, E>):Result<R, E> return switch r { case Ok(v): f(v); case Err(e): Err(e); };
	public static function or<T, E>(r:Result<T, E>, v:T):T return switch r { case Ok(x): x; case Err(_): v; };
	public static function all<T, E>(rs:Array<Result<T, E>>):Result<Array<T>, E> { var out = []; for (r in rs) switch r { case Ok(v): out.push(v); case Err(e): return Err(e); } return Ok(out); }
}
class Lazy<T> {
	var make:Null<Void->T>; var value:Null<T>;
	public function new(make:Void->T) this.make = make;
	public function get():T { if (make != null) { value = make(); make = null; } return value; }
	public function map<R>(f:T->R):Lazy<R> return new Lazy(() -> f(get()));
}
class Range {
	final a:Int; final b:Int; final step:Int;
	public function new(a, b, step = 1) { this.a = a; this.b = b; this.step = step; }
	public function iterator():Iterator<Int> { var i = a; return {hasNext: () -> step > 0 ? i < b : i > b, next: () -> { var v = i; i += step; v; }}; }
}
class Pairs<A, B> {
	final left:Iterator<A>; final right:Iterator<B>;
	public function new(l:Iterable<A>, r:Iterable<B>) { left = l.iterator(); right = r.iterator(); }
	public function hasNext() return left.hasNext() && right.hasNext();
	public function next() return {a: left.next(), b: right.next()};
}
class Editor {
	public var text(default, null) = "";
	final undos:Array<Void->Void> = []; final redos:Array<Void->Void> = [];
	public function new() {}
	function run(act:Void->Void, back:Void->Void) { act(); undos.push(() -> { back(); redos.push(() -> run(act, back)); }); }
	public function insert(at:Int, s:String) { run(() -> text = text.substr(0, at) + s + text.substr(at), () -> text = text.substr(0, at) + text.substr(at + s.length)); return this; }
	public function clear() { var old = text; run(() -> text = "", () -> text = old); return this; }
	public function undo() { var u = undos.pop(); if (u != null) u(); return u != null; }
	public function redo() { var r = redos.pop(); if (r != null) r(); return r != null; }
}
class Animal { public final name:String; public function new(n) name = n; public function sound() return "..."; }
class Dog extends Animal { override function sound() return "woof"; public function fetch() return name + " fetches"; }
class Main {
	static function parse(s:String):Result<Int, String> { var n = Std.parseInt(s); return n == null ? Err('bad "$s"') : Ok(n); }
	static function apply(f:Dog->Animal, d:Dog) return f(d).name;
	static function main() {
		Sys.println(Results.map(parse("12"), n -> n * 2)); Sys.println(Results.then(parse("x"), n -> Ok(n + 1)));
		Sys.println(Results.or(parse("?"), -1) + Results.or(parse("4"), 0));
		Sys.println(Results.all(["1", "2"].map(parse))); Sys.println(Results.all(["1", "b", "c"].map(parse)));
		var runs = 0; var lazy = new Lazy(() -> { runs++; [1, 2, 3]; }); var size = lazy.map(a -> a.length);
		Sys.println(runs + " " + size.get() + size.get() + " " + runs + " " + lazy.get());
		Sys.println([for (i in new Range(0, 10, 3)) i] + " " + [for (i in new Range(5, 0, -2)) i]);
		for (p in new Pairs(["a", "b", "c"], new Range(1, 3))) Sys.print(p.a + p.b + " "); Sys.println("");
		var e = new Editor().insert(0, "hello").insert(5, " world").insert(0, ">> ").clear();
		var log = [e.text]; while (e.undo()) log.push(e.text); while (e.redo()) log.push(e.text); Sys.println(log.join("|"));
		var d = new Dog("Rex"); Sys.println(apply((a:Animal) -> a, d) + apply(x -> new Dog(x.name + "2"), d));
		var zoo:Array<Animal> = [d, new Animal("Cow")]; Sys.println(zoo.map(a -> a.sound()).join(",") + " " + [for (a in zoo) if (Std.isOfType(a, Dog)) (cast a : Dog).fetch()]);
		var makers:Map<String, String->Animal> = ["dog" => n -> new Dog(n), "other" => Animal.new]; for (k in ["dog", "other"]) Sys.print(makers[k](k).sound() + " "); Sys.println("");
	}
}
