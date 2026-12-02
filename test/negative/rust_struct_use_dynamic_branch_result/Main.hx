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

class Main {
	static function main() {
		var a = new Vec2(1, 2);
		var b = new Vec2(3, 4);
		var flag = Sys.args().length > 100;
		var boxed:Dynamic = if (flag) a.add(b) else a; // dynamic-usage-guard: allow Negative fixture: a struct must not reach Dynamic through a branch.
		Sys.println(boxed != null);
	}
}
