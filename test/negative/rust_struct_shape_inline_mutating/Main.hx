@:rustStruct final class Counter {
	public var n:Int;

	public function new() {
		this.n = 0;
	}

	public inline function bump():Void {
		n++;
	}
}

class Main {
	static function main() {
		var c = new Counter();
		c.bump();
		Sys.println(c.n);
	}
}
