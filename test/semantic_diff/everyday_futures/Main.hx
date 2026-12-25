// A promise-like future chain with typed errors, mapping between types, and collecting several results.
enum Outcome<T, E> { Success(v:T); Failure(e:E); }
class Future<T> { var result:Null<Outcome<T, String>>; final waiting:Array<Outcome<T, String>->Void> = []; public function new() {}
	public static function of<T>(v:T):Future<T> { var f = new Future<T>(); f.resolve(Success(v)); return f; }
	public static function failed<T>(e:String):Future<T> { var f = new Future<T>(); f.resolve(Failure(e)); return f; }
	public function resolve(r:Outcome<T, String>) { if (result != null) return; result = r; for (w in waiting) w(r); waiting.resize(0); }
	public function handle(cb:Outcome<T, String>->Void) { if (result == null) waiting.push(cb); else cb(result); }
	public function map<R>(fn:T->R):Future<R> return next(v -> of(fn(v)));
	public function next<R>(fn:T->Future<R>):Future<R> { var out = new Future<R>(); handle(r -> switch r { case Success(v): fn(v).handle(out.resolve); case Failure(e): out.resolve(Failure(e)); }); return out; }
	public function recover(fn:String->T):Future<T> { var out = new Future<T>(); handle(r -> out.resolve(switch r { case Failure(e): Success(fn(e)); case ok: ok; })); return out; }
	public static function all<T>(fs:Array<Future<T>>):Future<Array<T>> { var out = new Future<Array<T>>(), got:Array<Null<T>> = [for (_ in fs) null], left = fs.length; if (left == 0) out.resolve(Success([])); for (i => f in fs) f.handle(r -> switch r { case Success(v): got[i] = v; if (--left == 0) out.resolve(Success([for (g in got) (g : T)])); case Failure(e): out.resolve(Failure('#$i $e')); }); return out; } }
class Main { static function show<T>(name:String, f:Future<T>) f.handle(r -> Sys.println(name + ": " + switch r { case Success(v): "ok " + Std.string(v); case Failure(e): "error " + e; }));
	static function main() { show("map", Future.of(3).map(n -> n * 2).map(n -> "n" + n)); show("fail", Future.of(1).next(n -> n > 1 ? Future.of(n) : Future.failed("small")).map(n -> n + 1)); show("recover", (Future.failed("x") : Future<Int>).recover(e -> e.length)); var late = new Future<Int>(); show("late", late.map(n -> n + 0.5)); Sys.println("before"); late.resolve(Success(4)); late.resolve(Success(5)); var a = new Future<String>(), b = new Future<String>(); show("all", Future.all([a, b])); b.resolve(Success("b")); a.resolve(Success("a")); show("none", Future.all(([] : Array<Future<Int>>))); show("one bad", Future.all([Future.of(1), Future.failed("no")])); } }
