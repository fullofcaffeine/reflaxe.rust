/**
	Contract for `@:rustStruct` under metal with `rust_no_hxrt` (haxe_rust-s67v): struct values are plain
	Rust `Copy` values, so a program built only from them needs no runtime crate. In metal, a struct that
	derives `PartialEq` may be compared with `==`, which compares field by field, and `rust.Vec<T>` can
	hold struct values (iterating it with `for` needs the runtime's iterator protocol, so the metal variant
	of test/snapshot/rust_struct_value covers that).
**/
@:rustStruct @:rustDerive("PartialEq") final class Vec2 {
	public final x:Float;
	public final y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	public function add(o:Vec2):Vec2 {
		return new Vec2(x + o.x, y + o.y);
	}

	public function scale(k:Float):Vec2 {
		return new Vec2(x * k, y * k);
	}

	public function length():Float {
		return Math.sqrt(x * x + y * y);
	}
}

class Main {
	static function main() {
		var position = new Vec2(0, 0);
		var velocity = new Vec2(1, 0.5);
		for (_ in 0...10)
			position = position.add(velocity.scale(0.1));
		var copy = position;
		var trail = new rust.Vec<Vec2>();
		trail.push(position);
		trail.push(velocity);
		if (copy != new Vec2(position.x, position.y) || trail.isEmpty() || Math.abs(position.length()) > 100.0) {
			var impossible = position.x;
			if (impossible == -1.0) {}
		}
	}
}
