// An Int stored where Float or Null<Float> is expected (haxe_rust-p906.3).
class Box<T> { public var v:T; public var maybe:Null<T> = null; public var all:Array<T> = []; public function new(v:T) this.v = v; public function set(x:T):T { v = x; all.push(x); return v; } }
class Point { public var x:Float; public var y:Null<Float>; public function new(x:Float, ?y:Float) { this.x = x; this.y = y; } }
typedef Rec = {a:Float, ?b:Float, c:Null<Float>};
enum Shape { Circle(r:Float); Maybe(r:Null<Float>); }
class Main {
	static function show(x:Float) Sys.println(x + 0.5);
	static function maybe(x:Null<Float>) Sys.println(x == null ? "null" : "" + (x + 0.5));
	static function opt(?x:Float, y:Float = 2) Sys.println(x == null ? y : x + y);
	static function give(n:Null<Int>):Null<Float> return n;
	static function pick(n:Int, f:Float, b:Bool):Float return b ? n : f;
	static function id<T>(v:T):T return v;
	static function main() {
		var n = 3; show(n);
		var b = new Box<Float>(n); Sys.println(b.v + 0.5); Sys.println(b.set(n) + 0.5); b.v = n; b.all.push(n); b.all[0] = n; Sys.println(b.all.length + b.all[0] + 0.5);
		var m:Null<Int> = 4; var none:Null<Int> = null; var f:Null<Float> = m; Sys.println(f + 0.5); f = none; Sys.println(f == null); f = n; Sys.println(f + 0.5);
		var a:Array<Float> = [1, n]; Sys.println(a[1] + 0.5);
		maybe(m); maybe(none); maybe(n); maybe(null); opt(n); opt(n, n); opt(m); opt(none);
		Sys.println(give(m) + 0.5); Sys.println(give(none) == null); Sys.println(pick(n, 1.5, true) + 0.5);
		var p = new Point(n, m); Sys.println(p.x + p.y + 0.5); p.y = none; p.x = m; Sys.println(p.y == null); p.y = n; Sys.println(p.y / 2);
		var r:Rec = {a: n, b: n, c: m}; Sys.println(r.a / 2 + r.b / 2 + r.c / 2); r.a = 5; r.c = n; r.b = none; Sys.println(r.a / 2 + r.c / 2);
		for (s in [Circle(n), Maybe(m), Maybe(none)]) Sys.println(switch s { case Circle(r): r / 2; case Maybe(r): r == null ? -1 : r / 2; });
		var map = new Map<String, Float>(); map["a"] = n; map.set("b", n); Sys.println(map["a"] / 2 + map["b"] / 2);
		var g = function(x:Float):Float return x / 2; Sys.println(g(n)); Sys.println(id((n : Float)) / 2);
		var fs:Array<Null<Float>> = [n, null, m]; Sys.println(fs[0] / 2); fs.push(m); Sys.println(fs[3] / 2);
		var sum:Float = 0; sum += n; sum = n; Sys.println(sum / 2); var t:Float = switch n { case 3: n; case _: 1.5; }; Sys.println(t / 2);
		var c = n > 2 ? m : none; var w:Float = c == null ? 0.5 : c; Sys.println(w / 2); var q:Float = m ?? 7; Sys.println(q / 2);
		b.maybe = n; Sys.println(b.maybe / 2); b.maybe = m; Sys.println(b.maybe / 2); b.maybe = none; Sys.println(b.maybe == null);
		var nb = new Box<Null<Float>>(n); Sys.println(nb.v / 2); nb.v = n; Sys.println(nb.v / 2); nb.v = none; Sys.println(nb.v == null);
		var chain:Float = 0; var other:Null<Float> = 0; chain = other = n; Sys.println(chain / 2 + other / 2);
		var sum2 = 0.5; for (i in 0...3) sum2 = Math.max(sum2, i); Sys.println(sum2 / 4);
	}
}
