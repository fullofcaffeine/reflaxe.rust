class GenericBase {
	public function new() {}

	public function differs<T>(expected:T, actual:T):Bool {
		return expected != actual;
	}

	public function label():String {
		return "base";
	}

	// A Rust lifetime can exist even when the Haxe method has no type parameters.
	@:rustGeneric("'ctx")
	public function decoratedLabel():String {
		return label();
	}

	public function identity<T>(value:T):T {
		return value;
	}

	public function childComparison<T>(_expected:T, _actual:T):Bool {
		return true;
	}
}
