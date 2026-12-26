import haxe.ds.Vector;
class St {
	public final _:Int;
	final _y:Int;
	public function new(_:Int, y:Int) { this._ = _; _y = y; }
	public function sum() return _ + _y;
}
class Main {
	static function sub(a:Int, __:Int):Int return a - __;
	static function both(_:Int, __:Int):Int return _ * 10 + __;
	static function main() {
		Sys.println(sub(5, 2) + " " + both(1, 2) + " " + new St(3, 4).sum());
		var f = (_:Int, __:Int) -> __ - _;
		Sys.println(f(2, 9));
		for (__ in [1, 2]) Sys.println(__);
	}
}
