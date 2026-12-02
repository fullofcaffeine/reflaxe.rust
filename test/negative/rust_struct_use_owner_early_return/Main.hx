@:rustStruct final class Vec2 {
	public final x:Float;
	public final y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}
}

class Body {
	public var pos:Vec2;

	public function new(skip:Bool) {
		if (skip)
			return;
		this.pos = new Vec2(1, 2);
	}
}

class Main {
	static function main() {
		Sys.println(new Body(false).pos.x);
	}
}
