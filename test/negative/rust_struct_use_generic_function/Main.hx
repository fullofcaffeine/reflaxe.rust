@:rustStruct final class Vec2 {
	public final x:Float;
	public final y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}
}

function same<T>(left:T, right:T):Bool {
	return left == right;
}

class Main {
	static function main() {
		var a = new Vec2(1, 2);
		var b = new Vec2(3, 4);
		Sys.println(same(a, b));
	}
}
