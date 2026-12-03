@:rustStruct final class Counter {
	public var n:Int;

	public function new() {
		this.n = 0;
	}
}

class Main {
	static var slot = 1;

	static function main() {
		var cs = [new Counter(), new Counter()];
		cs[slot].n += 5;
		Sys.println(cs[1].n);
	}
}
