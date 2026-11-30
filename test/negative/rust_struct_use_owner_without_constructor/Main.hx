@:rustStruct final class Vec2 {
	public final x:Float;
	public final y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	public function add(o:Vec2):Vec2 {
		return new Vec2(x + o.x, y + o.y);
	}
}

class Base {
	public var pos:Vec2;
}

class Child extends Base {
	public function new() {}
}

class Main {
	static function main() {
		Sys.println(new Child().pos.x);
	}
}
