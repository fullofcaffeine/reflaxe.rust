@:rustStruct final class Vec2 {
	public final x:Float;

	public function new(x:Float) {
		this.x = x;
	}

	public function toString(prefix:String = "v"):String {
		return prefix + x;
	}
}

class Main {
	static function main() {
		Sys.println("v is " + new Vec2(1));
	}
}
