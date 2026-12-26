import haxe.ds.Option;
class Cache<K, V> {
	final load:K->V; final order:Array<K> = []; final max:Int; final same:(K, K) -> Bool; final items:Array<{k:K, v:V}> = []; public var hits(default, null):Int = 0;
	public function new(max:Int, load:K->V, ?same:(K, K) -> Bool) { this.max = max; this.load = load; this.same = same != null ? same : (a, b) -> a == b; }
	public function get(k:K):V { for (i in items) if (same(i.k, k)) { hits++; items.remove(i); items.push(i); return i.v; } var v = load(k); if (items.length >= max) items.shift(); items.push({k: k, v: v}); return v; }
	public function keys():Array<K> return [for (i in items) i.k];
}
class Result<T> { public final value:Option<T>; public final error:String; function new(v, e) { value = v; error = e; }
	public static function ok<T>(v:T):Result<T> return new Result(Some(v), null); public static function fail<T>(e:String):Result<T> return new Result(None, e);
	public function map<R>(f:T->R):Result<R> return switch value { case Some(v): Result.ok(f(v)); case None: Result.fail(error); }
	public function or(d:T):T return switch value { case Some(v): v; case None: d; } }
class Main {
	static function parse(s:String):Result<Int> { var n = Std.parseInt(s); return n == null ? Result.fail("bad " + s) : Result.ok(n); }
	static function main() {
		var c = new Cache(2, (s:String) -> s.length); Sys.println(c.get("abc") + c.get("de") + c.get("abc")); c.get("x"); Sys.println(c.keys() + " " + c.hits);
		var d = new Cache<{x:Int}, String>(3, p -> "p" + p.x, (a, b) -> a.x == b.x); Sys.println(d.get({x: 1}) + d.get({x: 1}) + d.hits);
		Sys.println(parse("12").map(n -> n * 2).or(0)); Sys.println(parse("zz").map(n -> n + 0.5).or(-1)); Sys.println(parse("q").error); Sys.println(parse("4").map(n -> "n" + n).or("-"));
	}
}
