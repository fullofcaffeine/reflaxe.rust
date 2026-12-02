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
	static function main() {
		var v = new Vec2(1, 2);
		var read = () -> v.x;
		v.x = 5;
		Sys.println(read());
	}
}