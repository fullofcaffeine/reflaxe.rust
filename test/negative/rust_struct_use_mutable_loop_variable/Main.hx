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
		var ps = [new Vec2(1, 2), new Vec2(3, 4)];
		for (p in ps)
			p.scaleBy(2);
		Sys.println(ps.length);
	}
}