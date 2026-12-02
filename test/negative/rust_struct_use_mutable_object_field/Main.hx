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

class Holder {
	public var pos:Vec2;

	public function new() {
		pos = new Vec2(0, 0);
	}
}

class Main {
	static function main() {
		var holder = new Holder();
		holder.pos.x = 5;
		Sys.println(holder.pos.x);
	}
}