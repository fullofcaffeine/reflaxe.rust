/**
	A function type parameter `util<T>` prints as `util.T`, the same path as the class `util.T`.
	Per-compilation type classification caches must keep the two apart (haxe_rust-sz3l). Here the class
	is classified first; a parameter mistaken for the class would be cloned on `push` and fail to build.
**/
class Main {
	static function hold(t:util.T):Int {
		var u:util.T = t;
		return u.n;
	}

	static function util<T>(x:T, other:Array<T>):Int {
		other.push(x);
		return other.length;
	}

	static function main() {
		var t = new util.T(4);
		trace(hold(t));
		trace(util(3, [1]));
		trace(util("a", ["b"]));
		trace(util(t, []));
	}
}
