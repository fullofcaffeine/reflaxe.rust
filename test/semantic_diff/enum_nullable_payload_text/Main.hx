enum E<T> { A(v:Array<Null<T>>); Z; }
class Ops<T> {
	var items:Array<Null<T>> = [];
	public function new(x:T) { items.push(x); items.push(null); }
	public function o11():String return Std.string(A(items)) + Std.string(Z);
}
class Main { static function main() { Sys.println(new Ops("a").o11()); Sys.println(new Ops(1).o11()); } }
