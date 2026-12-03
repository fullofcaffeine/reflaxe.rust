/**
	Contract for inferred value structs (haxe_rust-bvhj): an ordinary class without `@:rustStruct`
	whose fields are all `final` Int/Float/Bool (or another such class), and whose values are never
	compared, nulled, reflected, or stored as Dynamic, lowers to a plain Rust `Copy` struct. Output must
	stay equal to the Haxe interpreter.

	- Construction, field reads, methods that build new values, and `this` passed as a value.
	- A nested inferred class field and a field initializer.
	- `Array<Vec2>` push, index, iteration, `map` with a closure, and a copy.
	- Writes by index that cannot land past the end: a read-modify-write (`pts[i] = pts[i].scale(2)`)
	  and an append (`pts[pts.length] = v`). No array of `Vec2` is shortened anywhere in this program,
	  which those writes require (see `inferred_value_struct_rejected` for writes that keep a class).
	- An ordinary class (mutable fields) that stores inferred values and replaces them.
	- A closure capturing a struct local, a static final value, and a bound method value.
	- `toString` called directly, through string concatenation, and through `Std.string`.
	- A validating constructor that throws, a computed `(get, never)` property, and a static counter.
	- Values passed to and returned from functions, and stored in an array field of another class.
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

	public function scale(k:Float):Vec2 {
		return new Vec2(x * k, y * k);
	}

	public function dot(o:Vec2):Float {
		return x * o.x + y * o.y;
	}

	public function lengthSquared():Float {
		return dot(this);
	}

	public function toString():String {
		return "(" + x + ", " + y + ")";
	}
}

class Rect {
	public final min:Vec2;
	public final max:Vec2;
	public final tag:Int = 7;

	public function new(min:Vec2, max:Vec2) {
		this.min = min;
		this.max = max;
	}

	public function area():Float {
		var d = max.add(min.scale(-1));
		return d.x * d.y;
	}

	public function contains(p:Vec2):Bool {
		return p.x >= min.x && p.x <= max.x && p.y >= min.y && p.y <= max.y;
	}

	public function toString():String {
		return "[" + min + " .. " + max + "]";
	}
}

class Ratio {
	public static var made = 0;

	public final n:Int;
	public final d:Int;
	public final exact:Bool;

	public var value(get, never):Float;

	public function new(n:Int, d:Int) {
		if (d == 0)
			throw "zero denominator";
		made++;
		this.n = n;
		this.d = d;
		this.exact = n % d == 0;
	}

	function get_value():Float {
		return n / d;
	}

	public function toString():String {
		return n + "/" + d + (exact ? " (exact)" : "");
	}
}

class Particle {
	public var pos:Vec2;
	public var vel:Vec2;

	public function new(pos:Vec2, vel:Vec2) {
		this.pos = pos;
		this.vel = vel;
	}

	public function step(dt:Float):Void {
		pos = pos.add(vel.scale(dt));
	}
}

class Path {
	public var points:Array<Vec2>;

	public function new() {
		points = [];
	}

	public function add(p:Vec2):Path {
		points.push(p);
		return this;
	}

	public function length():Float {
		var total = 0.0;
		for (i in 1...points.length) {
			var d = points[i].add(points[i - 1].scale(-1));
			total += Math.sqrt(d.lengthSquared());
		}
		return total;
	}
}

class Main {
	static final ORIGIN = new Vec2(0, 0);

	static function sum(points:Array<Vec2>):Vec2 {
		var acc = ORIGIN;
		for (p in points)
			acc = acc.add(p);
		return acc;
	}

	static function farthest(points:Array<Vec2>):Vec2 {
		var best = points[0];
		for (p in points)
			if (p.lengthSquared() > best.lengthSquared())
				best = p;
		return best;
	}

	static function main() {
		var a = new Vec2(1, 2);
		var b = a;
		var c = a.add(b);
		Sys.println(c.toString());
		Sys.println(c.lengthSquared());
		Sys.println("a is " + a);
		Sys.println(Std.string(b));

		var r = new Rect(new Vec2(0, 0), new Vec2(2, 3));
		Sys.println(r.area());
		Sys.println(r.tag);
		Sys.println(r.contains(new Vec2(1, 1)));
		Sys.println(r.min.toString());
		Sys.println("rect " + r);

		var pts = [for (i in 0...4) new Vec2(i, i * 2)];
		pts.push(new Vec2(10, 10));
		Sys.println(sum(pts).toString());
		Sys.println(farthest(pts).toString());
		Sys.println(pts[2].y);
		Sys.println(pts.length);
		var halves = pts.map(p -> p.scale(0.5));
		Sys.println(halves[4].toString());
		var copy = pts.copy();
		copy.push(new Vec2(-1, -1));
		Sys.println(pts.length + " " + copy.length + " " + copy[5].toString());
		for (i in 0...pts.length)
			pts[i] = pts[i].scale(2);
		pts[1] = pts[1].add(new Vec2(100, 0));
		pts[pts.length] = new Vec2(7, 7);
		Sys.println(pts.length + " " + pts[1].toString() + " " + pts[5].toString() + " " + copy[1].toString());

		var particle = new Particle(ORIGIN, new Vec2(1, 0.5));
		for (_ in 0...3)
			particle.step(2);
		Sys.println(particle.pos.toString());
		Sys.println(particle.vel.toString());

		var times = (k:Float) -> a.scale(k);
		Sys.println(times(3).toString());
		Sys.println(a.toString());

		var addToA = a.add;
		Sys.println(addToA(b).toString());
		Sys.println(pts.map(a.add)[4].toString());

		var half = new Ratio(1, 2);
		Sys.println(half + " = " + half.value);
		Sys.println(new Ratio(4, 2).toString());
		try {
			new Ratio(1, 0);
		} catch (e:String) {
			Sys.println("rejected: " + e);
		}
		Sys.println(Ratio.made);

		var path = new Path().add(new Vec2(0, 0)).add(new Vec2(3, 4)).add(new Vec2(6, 8));
		Sys.println(path.length());
		Sys.println(path.points[1].toString());
	}
}
