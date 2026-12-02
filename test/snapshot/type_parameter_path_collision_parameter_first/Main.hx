/**
	A function type parameter `util<T>` prints as `util.T`, the same path as the class `util.T`.
	Per-compilation type classification caches must keep the two apart (haxe_rust-sz3l). Here the type
	parameter is classified first; the class mistaken for it would have no Dynamic boxing decision.
**/
class Main {
	static function util<T>(x:T):T {
		var y:T = x;
		return y;
	}
	static function hold(t:util.T):Int {
		var u:util.T = t;
		var d:Dynamic = u; // dynamic-usage-guard: allow fixture boxes the class whose path equals a type parameter path
		trace(Std.string(d) + " " + u.n);
		return u.n;
	}
	static function main() {
		trace(util(3));
		var t = new util.T(4);
		trace(hold(t));
		trace(util(t).n);
	}
}
