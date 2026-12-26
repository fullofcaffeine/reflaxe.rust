enum Color { Red; Rgb(r:Int); }
class Par<T> { public var p:T; public function new(v:T, flag:Bool) { if (flag) return; p = v; } }
class Chi<T> extends Par<T> { public var seen:String; public function new(v:T, flag:Bool) { super(v, flag); seen = "after " + Std.string(p); } }
class Solo<T> { public var p:T; public var seen:String = "-"; public function new(v:T, flag:Bool) { helper(flag); if (flag) return; p = v; } function helper(f:Bool) { if (f) return; seen = "h"; } }
class Loop<T> { public var p:T; public var seen:String = ""; public function new(v:T, n:Int) { var i = 0; while (true) { if (i++ >= n) break; p = v; } seen = Std.string(p); } }
class Main { static function main() {
	for (f in [true, false]) { var c = new Chi("s", f); Sys.println(c.seen + " / " + c.p); var e = new Chi(Rgb(1), f); Sys.println(e.seen + " / " + e.p); var a = new Par([1], f); Sys.println(a.p);
		var s = new Solo("x", f); Sys.println(s.p + s.seen); var se = new Solo(Red, f); Sys.println(Std.string(se.p)); }
	for (n in 0...2) { Sys.println(new Loop("w", n).seen + new Loop(Red, n).seen); }
} }
