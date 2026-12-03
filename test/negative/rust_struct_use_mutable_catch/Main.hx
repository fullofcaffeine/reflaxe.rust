@:rustStruct final class Counter {
	public var n:Int;

	public function new() {
		this.n = 0;
	}
}

class Main {
	static function risky(k:Int):Int {
		if (k > 0)
			throw "boom";
		return k;
	}

	static function main() {
		var c = new Counter();
		try {
			risky(1);
		} catch (e:haxe.Exception) {
			c.n = 2;
		}
		Sys.println(c.n);
	}
}
