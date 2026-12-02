@:rustStruct final class Counter {
	public var n:Int;

	public function new() {
		this.n = 0;
	}
}

class Main {
	static function main() {
		var c = new Counter();
		try {
			c.n = 1;
			throw "boom";
		} catch (e:String) {
			Sys.println(c.n);
		}
	}
}
