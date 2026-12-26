class Unused { public var n:Int; public function new() n = 1; }
class Gen<T> { public var v:T; public function new(v:T) this.v = v; }
interface Shape { function area():Float; }
enum Wrap<T> { Lst(l:List<T>); G(g:Gen<T>); None; }
enum Item { U(u:Unused); S(s:Shape); Q(q:haxe.ds.GenericStack<Int>); B(b:haxe.io.BytesBuffer); Num(n:Int); Fn(f:Unused->List<Int>); Rec(r:{u:Unused}); }
class Main { static function show(i:Item):String return switch (i) { case Num(n): "n" + n; case U(u): "u" + u.n; case _: "other"; }
	static function main() { Sys.println(show(Num(3))); var w:Wrap<Int> = None; Sys.println(w == None); } }
