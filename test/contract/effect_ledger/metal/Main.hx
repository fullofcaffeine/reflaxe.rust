/**
	Metal-profile program of `test/scripts/effect-ledger.test.js`.

	Why / What / How
	- The ledger test needs one raw Rust expression in metal-checked code: `MetalRestrictionsPass` counts
	  it while the unit is printed, as a `raw-expr` effect.
	- `@:rustAllowRaw` permits the injection under strict mode; the metal pass still counts it, and
	  `rust_metal_allow_fallback` keeps that a warning.
**/
@:rustAllowRaw
class Main {
	static function main() {
		var x:Int = untyped __rust__("40 + 2");
		trace(x);
	}
}
