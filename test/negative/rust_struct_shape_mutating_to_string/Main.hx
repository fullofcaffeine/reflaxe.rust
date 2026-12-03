@:rustStruct final class Counter {
	public var n:Int;

	public function new() {
		this.n = 0;
	}

	public function toString():String {
		n++;
		return "Counter(" + n + ")";
	}
}

class Main {
	static function main() {
		Sys.println(new Counter().toString());
	}
}
