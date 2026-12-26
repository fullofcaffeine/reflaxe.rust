enum Color { Red; Rgb(r:Int); }
class Par<T> { public var p:T; public var seen:String; public function new() { seen = "ctor " + Std.string(p) + peek(); } public function peek():String return " peek " + Std.string(p); }
class Chi<T> extends Par<T> { public function new(v:T) { super(); p = v; } }
class Gra<T> extends Chi<T> { public var g:T; public function new(v:T) { super(v); g = p; } override public function peek():String return " gra " + Std.string(g) + Std.string(p); }
class Solo<T> { public var s:T; public var log:String; public function new(v:T) { log = show(); s = v; log += show(); } function show():String return Std.string(s); }
class Calm<T> { public var p:T; public var n:Int; public function new() { n = 3; bump(); } function bump():Void n++; }
class Made<T> extends Calm<T> { public function new(f:Void->T) { super(); p = f(); } }
class Leak<T> { public var v:T; static public var last:String = ""; public function new(v:T) { note(this); this.v = v; } static function note<U>(l:Leak<U>):Void last = Std.string(l.v); }
class Early<T> { public var v:T; public function new(v:T, stop:Bool) { if (stop) return; this.v = v; } }
class Main { static function main() {
	var o = new Chi("s"); Sys.println(o.seen + " / " + o.p); var g = new Gra("b"); Sys.println(g.seen + " / " + g.g);
	var gs = new Gra(["1"]); Sys.println(gs.seen + " / " + gs.g); Sys.println(new Solo("t").log + new Solo(["r"]).log);
	var m = new Made(() -> "made"); Sys.println(m.p + m.n); var m2 = new Made(() -> [1]); Sys.println(m2.p); new Leak("x"); Sys.println(Leak.last); Sys.println(new Early("a", true).v == null); Sys.println(new Early("a", false).v);
} }
