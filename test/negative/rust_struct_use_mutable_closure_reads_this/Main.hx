@:rustStruct final class Counter {
	public var n:Int;

	public function new() {
		this.n = 0;
	}

	public function bumpTwice():Int {
		var read = () -> n * 2;
		n = read() + 1;
		return read();
	}
}

class Main {
	static function main() {
		var c = new Counter();
		Sys.println(c.bumpTwice());
	}
}
