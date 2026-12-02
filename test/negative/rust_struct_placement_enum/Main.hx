@:rustStruct enum Direction {
	North;
	South;
}

@:rustStruct final class Vec2 {
	public final x:Float;

	public function new(x:Float) {
		this.x = x;
	}
}

class Main {
	static function main() {
		Sys.println(new Vec2(1).x);
	}
}
