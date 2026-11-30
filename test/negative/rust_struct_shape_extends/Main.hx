class Base {
	public function new() {}
}

@:rustStruct final class Vec2 extends Base {
	public final x:Float;

	public function new(x:Float) {
		super();
		this.x = x;
	}
}

class Main {
	static function main() {
		Sys.println(new Vec2(1).x);
	}
}
