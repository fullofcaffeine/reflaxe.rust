/**
	Top-level, so that `incr.other.Replacement` can take its path with `@:native("Renamed")` (this compiler
	reads `@:native` on a class as a Rust path, which has no dots). Replaced by it, then added
	back with another body (test steps "replace a class by one that takes its path with @:native" and "add
	the replaced class back with another body").
**/
class Renamed {
	public function new() {}

	public function value():Int {
		return 1;
	}
}
