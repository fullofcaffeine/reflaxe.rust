@:rustStruct final class Counter {
	public var n:Int;

	public function new() {
		this.n = 0;
	}

	@:rustMutating public function read():Int {
		return n;
	}
}

class Main {
	static function main() {
		Sys.println(new Counter().read());
	}
}
