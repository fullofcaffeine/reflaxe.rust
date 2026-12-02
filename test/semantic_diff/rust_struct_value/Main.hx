/**
	Contract for `@:rustStruct` (haxe_rust-s67v): an immutable final class lowers to a plain Rust `Copy`
	struct, passed and stored by value, with the same output as the Haxe interpreter.

	- Construction, field reads, methods that build new values, and `this` passed as a value.
	- A nested struct field and a field initializer.
	- `Array<Vec2>` push, index, iteration, and `map` with a closure.
	- An ordinary class that stores structs in mutable fields and replaces them.
	- A closure capturing a struct local, and a static final struct.
	- `toString` called directly and through string concatenation.
	- A validating constructor that throws, a computed `(get, never)` property, and a static counter.
	- Bound method values (`var add = a.add;`, `points.map(a.add)`).
	- A struct field in a base class assigned through `super(...)`, and in a class whose constructor
	  validates before assigning it (both store a side-effect-free placeholder first).
	- `pop()`/`shift()` with their results discarded (statements, loop bodies, branches, Void functions),
	  a computed `(get, set)` struct property on an ordinary class, and a recursive typedef.
**/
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

@:rustStruct final class Rect {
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
}

@:rustStruct final class Ratio {
	public static var made = 0;

	public final n:Int;
	public final d:Int;

	public var value(get, never):Float;

	public function new(n:Int, d:Int) {
		if (d == 0)
			throw "zero denominator";
		made++;
		this.n = n;
		this.d = d;
	}

	function get_value():Float {
		return n / d;
	}

	public function toString():String {
		return n + "/" + d;
	}
}

class Base {
	var ratio:Ratio;

	public function new(ratio:Ratio) {
		this.ratio = ratio;
	}

	public function describe():String {
		return "ratio " + ratio;
	}
}

class Derived extends Base {
	public function new() {
		super(new Ratio(1, 2));
	}
}

class Body {
	public var pos:Vec2;

	public function new(mass:Float, pos:Vec2) {
		if (mass <= 0)
			throw "mass must be positive";
		this.pos = pos;
	}
}

/** A computed `(get, set)` property of struct type: no storage of its own, so no initialization rule. **/
class Tracker {
	var stored:Vec2;

	public var current(get, set):Vec2;

	public function new(start:Vec2) {
		stored = start;
	}

	function get_current():Vec2 {
		return stored;
	}

	function set_current(value:Vec2):Vec2 {
		return stored = value;
	}
}

/** A recursive typedef: the struct checks must terminate on it. **/
typedef Tree = {
	var name:String;
	var children:Array<Tree>;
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

class Main {
	static final ORIGIN = new Vec2(0, 0);

	static function sum(points:Array<Vec2>):Vec2 {
		var acc = ORIGIN;
		for (p in points)
			acc = acc.add(p);
		return acc;
	}

	static function dropLast(points:Array<Vec2>):Void {
		points.pop();
	}

	static function countTree(tree:Tree):Int {
		var count = 1;
		for (child in tree.children)
			count += countTree(child);
		return count;
	}

	static function main() {
		var a = new Vec2(1, 2);
		var b = a;
		var c = a.add(b);
		Sys.println(c.toString());
		Sys.println(c.lengthSquared());
		Sys.println("a is " + a);

		var r = new Rect(new Vec2(0, 0), new Vec2(2, 3));
		Sys.println(r.area());
		Sys.println(r.tag);
		Sys.println(r.contains(new Vec2(1, 1)));
		Sys.println(r.min.toString());

		var pts = [for (i in 0...4) new Vec2(i, i * 2)];
		pts.push(new Vec2(10, 10));
		Sys.println(sum(pts).toString());
		Sys.println(pts[2].y);
		Sys.println(pts.length);
		var halves = pts.map(p -> p.scale(0.5));
		Sys.println(halves[4].toString());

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
		try {
			new Ratio(1, 0);
		} catch (e:String) {
			Sys.println("rejected: " + e);
		}
		Sys.println(new Derived().describe());
		Sys.println(Ratio.made);

		var body = new Body(2, new Vec2(3, 4));
		Sys.println(body.pos.toString());

		var shorter = pts.copy();
		shorter.pop();
		Sys.println(shorter.length);
		while (shorter.length > 2) {
			shorter.pop();
		}
		if (shorter.length > 0)
			shorter.shift();
		dropLast(shorter);
		Sys.println(shorter.length);

		var tracker = new Tracker(a);
		tracker.current = tracker.current.add(b);
		Sys.println(tracker.current.toString());

		var tree:Tree = {name: "root", children: [{name: "leaf", children: []}, {name: "leaf", children: []}]};
		Sys.println(countTree(tree));

		#if (reflaxe_rust_profile == "metal")
		// Metal can keep struct values in a native `rust.Vec` and iterate it. Prints nothing, so the
		// portable variant and the interpreter share one expected output.
		var native = new rust.Vec<Vec2>();
		for (p in pts)
			native.push(p);
		var nativeTotal = new Vec2(0, 0);
		for (p in native)
			nativeTotal = nativeTotal.add(p);
		if (nativeTotal.x != 16 || nativeTotal.y != 22)
			throw "rust.Vec of structs summed to " + nativeTotal;
		#end
	}
}
