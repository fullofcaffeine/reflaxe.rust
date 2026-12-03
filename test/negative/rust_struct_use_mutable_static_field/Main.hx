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
	static var origin = new Vec2(0, 0);

	static function main() {
		origin.x = 5;
		Sys.println(origin.x);
	}
}