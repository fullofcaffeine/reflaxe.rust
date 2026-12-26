enum Color { Red; Green; }
// The parent leaves its field to the child's constructor.
abstract class Abs<T> { public var v:T; public function show():String return "v=" + Std.string(v); }
class Con<T> extends Abs<T> { public function new(x:T) { v = x; } }
class Par<T> { public var v:T; public var n:Int; public function new() { n = 1; } }
class Kid<T> extends Par<T> { public function new(x:T) { super(); v = x; } }
// An empty child: its objects have the unset field too.
class Late<T> extends Par<T> { public function new() { super(); } }
// Two values for one field: the second one counts.
class Slot<T> { public var a:T; public var b:T; public function new(v:T) { a = v; a = null; } }
class Pick<T> { public var at:T; public function new(c:Bool, xs:Array<T>) { at = c ? xs[0] : xs[1]; } }
class Choose<T> { public var at:T; public var n:Int; public function new(k:Int, xs:Array<T>) { n = k * 2; at = switch (k) { case 0: xs[0]; default: xs[1]; } } }
class Hold<T> { public var at:T; public var n:Int = 2; public function new() {} }
class Maker<T> { public function new() {} public function make():Hold<T> return new Hold<T>(); }
class Ints extends Maker<Int> { public function new() super(); }
class Main { static function main() {
	Sys.println(new Con<Color>(Green).show()); Sys.println(new Kid<Color>(Red).v); Sys.println(new Kid(5).n);
	var p = new Par<Int>(); p.v = 4; Sys.println(p.v); var l = new Late<Int>(); l.v = 6; Sys.println(l.v + l.n);
	Sys.println(new Pick(true, ["x", "y"]).at + new Pick(false, ["x", "y"]).at); Sys.println(new Choose(0, [1, 2]).at + new Choose(3, [1, 2]).at);
	var big = new Hold<haxe.Int64>(); big.at = haxe.Int64.ofInt(3); Sys.println(haxe.Int64.toStr(big.at));
	var made = new Ints().make(); made.at = 8; Sys.println(made.at);
	Sys.println(new Slot([1]).a == null);
} }
