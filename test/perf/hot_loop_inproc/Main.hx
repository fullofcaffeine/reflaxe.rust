import rust.Vec;
import rust.process.CurrentProcess;

/**
 * Why: A benchmark must not let Rust replace known inputs with a constant result.
 * What: This fixture-local, precisely typed extern exposes Rust's optimization
 * barrier for an Int. It is instrumentation, not part of the arithmetic kernel.
 * How: The existing module-shaped extern lowering calls std::hint::black_box
 * directly. No handwritten native helper or hxrt dependency is required.
 */
@:native("std::hint")
private extern class BenchmarkHint {
	@:native("black_box")
	public static function opaqueInt(value:Int):Int;
}

/**
 * Why: The portable, metal, and runtime-free lanes must execute the same work.
 * What: One arithmetic batch emits its exact checksum as four little-endian bytes.
 * How: Inputs cross an optimization barrier before the kernel, and the existing
 * typed native process facade exposes the result without requiring hxrt. Process
 * startup, instrumentation, and the final write are part of the measured batch.
 */
class Main {
	static inline final INNER_ITERS = 4_000_000;
	static inline final WARMUP_ITERS = 1_024;
	static inline final OUTER_RUNS = 24;

	static function main() {
		var innerIters = BenchmarkHint.opaqueInt(INNER_ITERS);
		var outerRuns = BenchmarkHint.opaqueInt(OUTER_RUNS);
		var seed = BenchmarkHint.opaqueInt(0x2BAD);
		var acc = crunch(seed, WARMUP_ITERS);

		var run = 0;
		while (run < outerRuns) {
			acc = crunch((acc + run) & 0x7FFFFFFF, innerIters);
			run = run + 1;
		}

		switch CurrentProcess.writeStdout(Vec.of([acc & 0xFF, (acc >>> 8) & 0xFF, (acc >>> 16) & 0xFF, (acc >>> 24) & 0xFF])) {
			case Ok(_):
			case Err(_): CurrentProcess.exit(1);
		}
	}

	static function crunch(seed:Int, iterations:Int):Int {
		var acc = seed;
		var i = 0;
		while (i < iterations) {
			acc = (acc + (((i * 31) ^ (i >>> 3)) & 0x7FFFFFFF)) & 0x7FFFFFFF;
			i = i + 1;
		}
		return acc;
	}
}
