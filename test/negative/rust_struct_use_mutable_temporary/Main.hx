@:rustStruct final class Vec2 {
	public var x:Float;
	public var y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	public function scaleBy(k:Float):Void {
		x *= k;
		y *= k;
	}
}

class Main {
	static function make():Vec2 {
		return new Vec2(1, 2);
	}

	static function main() {
		make().x = 5;
	}
}