@:rustStruct final class Vec2 {
	public final x:Float;
	public final y:Float;

	public function new(x:Float) {
		this.x = x;
		this.y = this.x * 2;
	}
}

class Main {
	static function main() {
		Sys.println(new Vec2(1).y);
	}
}
