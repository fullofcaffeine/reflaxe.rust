/**
	A compound assignment of an Int to a Float widens the Int, as Haxe does (haxe_rust-5k9e). `f *= 2`
	used to fail to compile because Rust has no implicit Int-to-Float conversion.
**/
class P {
	public static var total:Float = 0.25;

	public var f:Float = 1.5;
	public var scaled(get, set):Float;

	var stored:Float = 2.0;

	public function new() {}

	function get_scaled():Float {
		return stored;
	}

	function set_scaled(v:Float):Float {
		return stored = v;
	}
}

class Main {
	static function main() {
		var f = 1.5;
		f *= 2;
		f -= 1;
		f /= 4;
		f += 1;
		var i = 3;
		f += i;
		Sys.println(f);

		var p = new P();
		p.f *= 2;
		P.total += 2;
		var arr = [1.5];
		arr[0] += 2;
		arr[0] *= i;
		var rec = {g: 0.5};
		rec.g *= 8;
		Sys.println(p.f + " " + P.total + " " + arr[0] + " " + rec.g);

		var shared = 0.5;
		var bump = () -> {
			shared *= 4;
			shared -= 1;
		};
		bump();
		var asValue = (f *= 2);
		Sys.println(shared + " " + asValue);

		// A remainder, a compound right side, and a property target.
		var g = 7.5;
		g %= 2;
		var a = 2;
		var b = 3;
		g += a + b;
		p.scaled *= a;
		Sys.println(g + " " + p.scaled);
	}
}
