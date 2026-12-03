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
	static function grow(p:Vec2):Float {
		p.x += 1;
		return p.x;
	}

	static function main() {
		Sys.println(grow(new Vec2(1, 2)));
	}
}