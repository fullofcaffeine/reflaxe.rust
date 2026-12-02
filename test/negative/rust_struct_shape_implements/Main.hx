interface HasX {
	function getX():Float;
}

@:rustStruct final class Vec2 implements HasX {
	public final x:Float;

	public function new(x:Float) {
		this.x = x;
	}

	public function getX():Float {
		return x;
	}
}

class Main {
	static function main() {
		Sys.println(new Vec2(1).x);
	}
}
