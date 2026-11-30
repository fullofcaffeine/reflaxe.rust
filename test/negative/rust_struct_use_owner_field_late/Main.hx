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

	public function new() {
		describe();
		pos = new Vec2(0, 0);
	}

	function describe():Void {
		Sys.println("body");
	}
}

class Main {
	static function main() {
		Sys.println(new Body().pos.x);
	}
}
