/**
	Native `haxe.Int64` arithmetic (haxe_rust-88cu) compiles to plain Rust `i64` with no runtime crate under
	metal + `rust_no_hxrt`. `/`, `%`, `toInt`, `fromFloat`, and `parseString` can throw, so they still need the
	runtime, and such a build reports them with HXRS-NO-HXRT-ELIGIBILITY at the call site.
	The Haxe JVM target prints the same two bytes (1 0).
**/
import haxe.Int64;

class Main {
	static function main() {
		var a = Int64.make(1, 2);
		var b = a * Int64.ofInt(3) + Int64.ofInt(-7);
		var c = b >>> 4;
		var d = Int64.neg(b) << 3;
		var check = (b.low ^ c.high) + Int64.compare(c, d) + (Int64.ucompare(d, c) > 0 ? 1 : 0);
		switch rust.process.CurrentProcess.writeStdout(rust.Vec.of([check & 0xFF, (check >>> 8) & 0xFF])) {
			case Ok(_):
			case Err(_): rust.process.CurrentProcess.exit(1);
		}
	}
}
