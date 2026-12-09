package incr;

/**
	`@:generic`: Haxe builds `Gen_Int` without running build macros, so the re-typed hook never sees it and
	lists it as `not tracked` (lowered again on every request). A step edits this body.
**/
@:generic
class Gen<T> {
	public var value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function get():T {
		return value;
	}
}
