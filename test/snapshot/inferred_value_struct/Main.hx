/**
	Generated-shape contract for inferred value structs (haxe_rust-bvhj).

	`Vec2` and `Segment` have no `@:rustStruct`, but every field is `final` and no use can tell a copy
	from a shared reference, so both lower to `#[derive(Clone, Copy, Debug)]` structs with by-value
	`self` methods, exactly like an explicit `@:rustStruct` class, and carry no `HxRef`. `Ticket` has
	the same shape but is compared by identity, so it stays a shared class (`HxRef`).
	`value_struct_inference.txt` (from `-D rust_value_struct_inference_report`) records both decisions.
**/
class Vec2 {
	public final x:Float;
	public final y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	public function add(o:Vec2):Vec2 {
		return new Vec2(x + o.x, y + o.y);
	}

	public function toString():String {
		return "(" + x + ", " + y + ")";
	}
}

class Segment {
	public final from:Vec2;
	public final to:Vec2;

	public function new(from:Vec2, to:Vec2) {
		this.from = from;
		this.to = to;
	}

	public function midpoint():Vec2 {
		var sum = from.add(to);
		return new Vec2(sum.x / 2, sum.y / 2);
	}
}

class Ticket {
	public final id:Int;

	public function new(id:Int) {
		this.id = id;
	}
}

class Main {
	static function total(points:Array<Vec2>):Vec2 {
		var acc = new Vec2(0, 0);
		for (p in points)
			acc = acc.add(p);
		return acc;
	}

	static function main() {
		var segment = new Segment(new Vec2(0, 0), new Vec2(4, 2));
		var points = [segment.from, segment.to, segment.midpoint()];
		Sys.println(total(points).toString());
		Sys.println("mid " + segment.midpoint());
		var ticket = new Ticket(1);
		var same = ticket;
		Sys.println(ticket == same);
	}
}
