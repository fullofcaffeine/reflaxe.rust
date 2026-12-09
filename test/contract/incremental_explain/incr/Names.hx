package incr;

/**
	`fooBar` and `foo_bar` both want the Rust name `foo_bar`, so the Rust name of each depends on the
	other being kept. `@:dce` lets dead-code elimination remove `fooBar` when `Main` stops calling it,
	which renames `foo_bar` in this file and in `NamesUser`. Never edited.
**/
@:dce
class Names {
	public function new() {}

	public function fooBar():Int {
		return 1;
	}

	public function foo_bar():Int {
		return 2;
	}
}
