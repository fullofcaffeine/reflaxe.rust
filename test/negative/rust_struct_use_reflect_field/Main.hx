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

class Body {
	public var pos:Vec2;

	public function new(pos:Vec2) {
		this.pos = pos;
	}
}

class Main {
	static function main() {
		var body = new Body(new Vec2(1, 2));
		Sys.println(Reflect.field(body, "pos") != null); // dynamic-usage-guard: allow Negative fixture: reflection must not box a struct field.
	}
}
