// Static methods of a generic class, with and without type parameters of their own.
class Box<T> {
	public var v:T;
	public static var made = 0;
	static final start = 2;
	public function new(v:T) { this.v = v; made++; }
	public static function make<T>(v:T):Box<T> return new Box(v);
	public static function pair<A, T>(a:A, t:T):String return Std.string(a) + t;
	public function twice():Int return helper(start) + Box.helper(1);
	static function helper(n:Int):Int return n > 3 ? n : helper(n + 1);
	static public dynamic function hook(n:Int):Int return n;
}
class Sub<T> extends Box<T> { public static function make<T>(v:T):Sub<T> return new Sub(v); public function both() return twice() + Box.pair(v, v).length; }
class Main { static function main() {
	Sys.println(Box.make("a").v + Box.make(1).v + Box.pair(1, "x") + Box.made + Sub.make("zz").both());
	var f = Box.pair.bind(2, _); Sys.println(f("q") + Box.hook(3));
	var g:Int->Box<Int> = Box.make; Sys.println(g(4).v + [1, 2].map(Box.make).length);
} }
