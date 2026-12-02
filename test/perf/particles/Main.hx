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
 * Why: Small value types are where a Haxe class pays most for reference semantics (an Arc, a lock,
 * and an allocation per value). This workload measures the immutable value-struct path
 * (`@:rustStruct`, haxe_rust-s67v) against handwritten Rust (haxe_rust-jdio).
 * What: A 2D vector with value-returning methods; every step builds new values.
 * How: `-D particles_reference_class` drops `@:rustStruct`, so the same program measures an ordinary
 * Haxe class with reference semantics (the lane compared with the handwritten Rc model).
 */
#if !particles_reference_class @:rustStruct #end
final class Vec2 {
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
}

/**
 * Why: The portable and metal lanes and both handwritten Rust references must execute the same work.
 * What: 10,000 particles advance 1,000 steps (`pos = pos + vel * dt`); the truncated sum of all final
 * coordinates is written as four little-endian bytes.
 * How: Sizes and the time step cross an optimization barrier before the kernel; the independent
 * oracle in test/scripts/perf-particles-observability.test.js derives the expected sum
 * analytically. Process startup, setup, and the final write are inside the measured batch.
 */
class Main {
	static inline final PARTICLES = 10_000;
	static inline final STEPS = 1_000;

	static function main() {
		var count = BenchmarkHint.opaqueInt(PARTICLES);
		var steps = BenchmarkHint.opaqueInt(STEPS);
		var dt = BenchmarkHint.opaqueFloat(0.01);
		var pos = [for (i in 0...count) new Vec2(i * 0.5, i * 0.25)];
		var vel = [for (i in 0...count) new Vec2(1.0 + (i % 7) * 0.01, 0.5 - (i % 5) * 0.01)];

		for (_ in 0...steps)
			for (i in 0...count)
				pos[i] = pos[i].add(vel[i].scale(dt));

		var sum = 0.0;
		for (p in pos)
			sum += p.x + p.y;
		var checksum = Std.int(sum);

		switch CurrentProcess.writeStdout(Vec.of([checksum & 0xFF, (checksum >>> 8) & 0xFF, (checksum >>> 16) & 0xFF, (checksum >>> 24) & 0xFF])) {
			case Ok(_):
			case Err(_): CurrentProcess.exit(1);
		}
	}
}
