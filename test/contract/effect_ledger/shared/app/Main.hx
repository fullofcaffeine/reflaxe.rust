package app;

/**
	Program of `test/scripts/effect-ledger.test.js` in which two units print one Rust file: this main
	class and the root-package class `Main` both write `src/main.rs` (haxe_rust-14ou, a known bug).
	The file's `printed` and `source-map` values are recorded once, by the unit that printed it last.
**/
class Main {
	static function main() {
		trace(new std.Main().label());
	}
}
