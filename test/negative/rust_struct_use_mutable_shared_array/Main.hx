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
	static function count(items:Array<Vec2>):Int {
		return items.length;
	}

	static function main() {
		var ps = [new Vec2(1, 2)];
		Sys.println(count(ps));
		ps[0].x = 5;
		Sys.println(ps[0].x);
	}
}