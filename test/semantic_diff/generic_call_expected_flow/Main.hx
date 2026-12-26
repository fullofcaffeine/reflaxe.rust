class Cell<T> { public var v:T; public function new(v:T) this.v = v; public static function of<T>(v:T, ?tag:String):Cell<T> return new Cell(v); }
class Pair<A, B> { public final a:A; public final b:B; public function new(a, b) { this.a = a; this.b = b; } }
class Main {
	static function a(s:String):Cell<Int> { var n = Std.parseInt(s); if (n == null) return new Cell(-1); return new Cell(n); }
	static function b(s:String):Cell<Int> { var n = Std.parseInt(s); return switch n { case null: Cell.of(0); case 7: Cell.of(n, "x"); case v: { var k = v; Cell.of(k); } } }
	static function c(m:Map<String, Float>, k:String):Pair<String, Float> { var v = m[k]; return if (v != null) new Pair(k, v) else new Pair(k, 0.5); }
	static function use(c:Cell<Int>):Int return c.v + 1;
	static function main() {
		Sys.println(a("5").v + a("x").v); Sys.println(b("7").v + b("8").v + b("q").v); Sys.println(c(["a" => 1.25], "a").b + c([], "z").b);
		var n = Std.parseInt("41"); Sys.println(use(Cell.of(n))); Sys.println(use(new Cell(n))); var cell:Cell<Int> = null; cell = Cell.of(n); Sys.println(cell.v);
		var f = (s:String) -> { var q = Std.parseInt(s); return (q == null ? new Cell(1) : new Cell(q) : Cell<Int>); }; Sys.println(f("3").v + f("").v);
		var keep:Cell<Null<Int>> = Cell.of(null); Sys.println(keep.v); keep = Cell.of(Std.parseInt("x")); Sys.println(keep.v == null);
		var list:Array<Cell<Int>> = []; list.push(Cell.of(n)); Sys.println(list[0].v);
	}
}
