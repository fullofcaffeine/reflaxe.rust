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

abstract Position(Vec2) {
	public inline function new(x:Float, y:Float) {
		this = new Vec2(x, y);
	}
}

class Main {
	static function main() {
		var p = new Position(1, 2);
		Sys.println(p != null);
	}
}
