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

function unbox(value:Dynamic):Vec2 { // dynamic-usage-guard: allow Negative fixture: Dynamic must not become a struct.
	return value;
}

class Main {
	static function main() {
		var a = new Vec2(1, 2);
		var b = new Vec2(3, 4);
		Sys.println(unbox(a.x).x);
	}
}
