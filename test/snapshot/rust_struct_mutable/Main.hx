/**
	Mutable `@:rustStruct` values in metal (haxe_rust-pfb4).

	A struct with `var` fields is a plain Rust `Copy` struct with value semantics: assigning it,
	passing it, storing it in an array, or reading `arr[i]` copies it. Methods that write a field
	take `&mut self`; the others take `self` by value. This program prints the same text on every
	Haxe target because no copy is changed after it is made, except in `copiesAreIndependent`,
	whose expected output is Rust's value semantics (see `intended_metal/stdout.txt`).
**/
@:rustStruct final class Vec2 {
	public var x:Float;
	public var y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}

	/** Writes fields: `&mut self`. **/
	public function addInPlace(o:Vec2):Void {
		x += o.x;
		y += o.y;
	}

	/** Calls a mutating method on `this`: also `&mut self`. **/
	public function scaleBy(k:Float):Void {
		x *= k;
		y *= k;
	}

	/** Reads only: `self` by value. **/
	public function length2():Float {
		return x * x + y * y;
	}

	public function toString():String {
		return "(" + x + ", " + y + ")";
	}
}

@:rustStruct final class Particle {
	public var pos:Vec2;
	public var vel:Vec2;
	public var steps:Int;

	public function new(pos:Vec2, vel:Vec2) {
		this.pos = pos;
		this.vel = vel;
		this.steps = 0;
	}

	/** Mutates a nested struct field and an Int field. **/
	public function step(dt:Float):Void {
		pos.x += vel.x * dt;
		pos.y += vel.y * dt;
		steps++;
	}

	/** Calls a mutating method on a struct field of `this`. **/
	public function bounce():Void {
		vel.scaleBy(-1);
	}
}

class Main {
	static function locals():Void {
		var v = new Vec2(1, 2);
		v.x = 10;
		v.y += 5;
		v.addInPlace(new Vec2(1, 1));
		v.scaleBy(2);
		Sys.println("local " + v + " len2=" + v.length2());
	}

	static function nested():Void {
		var p = new Particle(new Vec2(0, 0), new Vec2(1, 2));
		p.step(0.5);
		p.step(0.5);
		p.bounce();
		p.step(1);
		p.pos.y -= 1;
		p.steps += 10;
		Sys.println("particle pos=" + p.pos + " vel=" + p.vel + " steps=" + p.steps);
	}

	static function arrayInPlace(count:Int):Void {
		var ps:Array<Particle> = [];
		for (i in 0...count)
			ps.push(new Particle(new Vec2(i, 0), new Vec2(1, i)));
		for (round in 0...3) {
			for (i in 0...ps.length) {
				ps[i].step(0.25);
				ps[i].pos.x += 1;
				ps[i].vel.y *= 0.5;
			}
		}
		ps[0].bounce();
		ps[0].step(1);
		var sum = new Vec2(0, 0);
		for (i in 0...ps.length)
			sum.addInPlace(ps[i].pos);
		Sys.println("array first=" + ps[0].pos + " steps=" + ps[0].steps + " sum=" + sum);
	}

	/** Value semantics: every copy is independent (Rust semantics, metal only). **/
	static function copiesAreIndependent():Void {
		var a = new Vec2(1, 1);
		var b = a;
		b.x = 99;
		Sys.println("copy a=" + a + " b=" + b);
		var ps = [new Vec2(1, 1)];
		var first = ps[0];
		first.x = 50;
		Sys.println("element ps0=" + ps[0] + " first=" + first);
		ps[0] = first;
		Sys.println("stored ps0=" + ps[0]);
	}

	/**
		Haxe's typer rewrites `p.pos.x += v` and `++ps[1].steps` with a hidden holder copy (`fh`, or `fh1`,
		`fh2`, ... when a local already has that name); every update must still change the real value. The
		value of a plain assignment runs before a local index is read, and a mutating call's receiver index
		is read before its arguments, as in Haxe's interpreter.
	**/
	static function holdersAndOrder(count:Int):Void {
		var fh = 2;
		var p = new Particle(new Vec2(1, 1), new Vec2(2, 3));
		p.pos.x += fh;
		++p.pos.y;
		var ps = [for (i in 0...count) new Particle(new Vec2(i, 0), new Vec2(0, 1))];
		++ps[1].steps;
		var i = 0;
		ps[i].pos.y = (i++) + 5;
		i = 0;
		ps[i].vel.addInPlace(new Vec2(i++, 10));
		var v = new Vec2(1, 2);
		v.addInPlace(v);
		Sys.println("holders p=" + p.pos + " ps1=" + ps[1].pos + "/" + ps[1].steps + " ps0vel=" + ps[0].vel + " v=" + v + " i=" + i);
	}

	static function main() {
		locals();
		nested();
		arrayInPlace(Std.parseInt("4"));
		holdersAndOrder(Std.parseInt("3"));
		copiesAreIndependent();
	}
}
