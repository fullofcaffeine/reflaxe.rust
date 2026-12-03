@:rustStruct final class Counter {
	public var n:Int;

	public function new() {
		this.n = 0;
	}
}

class Main {
	static function main() {
		var cs = [new Counter(), new Counter()];
		for (k => c in cs)
			c.n = k + 1;
		Sys.println(cs.length);
	}
}
