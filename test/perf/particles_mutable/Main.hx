import rust.Vec;
import rust.process.CurrentProcess;

/**
 * Why: A benchmark must not let Rust replace known inputs with a constant result.
 * What: This fixture-local, precisely typed extern exposes Rust's optimization barrier for the
 * particle count, step count, and time step. It is instrumentation, not part of the kernel.
 * How: The existing module-shaped extern lowering calls std::hint::black_box directly.
 */
@:native("std::hint")
private extern class BenchmarkHint {
	@:native("black_box")
	public static function opaqueInt(value:Int):Int;

	@:native("black_box")
	public static function opaqueFloat(value:Float):Float;
}

/**
 * Why: Rust code updates small structs in place (`for p in &mut ps { p.pos.x += ... }`). This workload
 * measures metal's mutable value structs (haxe_rust-pfb4) against that handwritten form.
 * What: The particles workload of `test/perf/particles` with a mutable `Particle` that holds its
 * position and velocity and steps itself in place through `&mut self`.
 * How: The arithmetic is the one of the immutable lane (`pos + vel * dt` per coordinate), so the same
 * analytic oracle predicts the checksum. Metal only: mutable struct fields follow Rust value semantics.
 */
@:rustStruct final class Vec2 {
	public var x:Float;
	public var y:Float;

	public function new(x:Float, y:Float) {
		this.x = x;
		this.y = y;
	}
}

@:rustStruct final class Particle {
	public var pos:Vec2;
	public var vel:Vec2;

	public function new(pos:Vec2, vel:Vec2) {
		this.pos = pos;
		this.vel = vel;
	}

	public function step(dt:Float):Void {
		pos.x += vel.x * dt;
		pos.y += vel.y * dt;
	}
}

/**
 * Why: The metal lane and the handwritten Rust reference must execute the same work.
 * What: 10,000 particles advance 1,000 steps in place; the truncated sum of all final coordinates is
 * written as four little-endian bytes, exactly as in `test/perf/particles`.
 * How: Sizes and the time step cross an optimization barrier before the kernel.
 */
class Main {
	static inline final PARTICLES = 10_000;
	static inline final STEPS = 1_000;

	static function main() {
		var count = BenchmarkHint.opaqueInt(PARTICLES);
		var steps = BenchmarkHint.opaqueInt(STEPS);
		var dt = BenchmarkHint.opaqueFloat(0.01);
		var ps = [for (i in 0...count) new Particle(new Vec2(i * 0.5, i * 0.25), new Vec2(1.0 + (i % 7) * 0.01, 0.5 - (i % 5) * 0.01))];

		for (_ in 0...steps)
			for (i in 0...ps.length)
				ps[i].step(dt);

		var sum = 0.0;
		for (p in ps)
			sum += p.pos.x + p.pos.y;
		var checksum = Std.int(sum);

		switch CurrentProcess.writeStdout(Vec.of([checksum & 0xFF, (checksum >>> 8) & 0xFF, (checksum >>> 16) & 0xFF, (checksum >>> 24) & 0xFF])) {
			case Ok(_):
			case Err(_): CurrentProcess.exit(1);
		}
	}
}
