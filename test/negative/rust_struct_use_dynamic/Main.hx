@:rustStruct final class Vec2 {
	public final x:Float;
	public final y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}
}

class Main {
	static function main() {
		var a = new Vec2(1, 2);
		var b = new Vec2(3, 4);
		var d:Dynamic = a; // dynamic-usage-guard: allow Negative fixture: a struct must not flow into Dynamic.
		Sys.println(d != null);
	}
}
