/** An abstract over an array of nullable values, used with known types and from generic code. **/
abstract Opt<T>(Array<Null<T>>) {
	public inline function new() this = [null];
	public function set(v:T):Void this[0] = v;
	public function get():Null<T> return this[0];
	public function or(v:T):T { var held = this[0]; return held == null ? v : held; }
	public static function of<U>(v:U):Opt<U> { var o = new Opt<U>(); o.set(v); return o; }
}
class Main {
	static function both<T>(o:Opt<T>, v:T):String { var before = o.get() == null; o.set(v); return before + " " + o.get() + " " + o.or(v); }
	static function main() {
		var i = new Opt<Int>(); Sys.println(i.get()); Sys.println(both(i, 5)); Sys.println(i.get());
		var s = new Opt<String>(); Sys.println(s.or("none")); Sys.println(both(s, "text"));
		Sys.println(Opt.of([1, 2]).get()); Sys.println(Opt.of(2.5).or(1));
	}
}
