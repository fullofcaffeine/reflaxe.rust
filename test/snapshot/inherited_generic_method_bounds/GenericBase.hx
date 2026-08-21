class GenericBase {
	public function new() {}

	public function differs<T>(expected:T, actual:T):Bool {
		return expected != actual;
	}

	public function label():String {
		return "base";
	}

	public function identity<T>(value:T):T {
		return value;
	}

	public function childComparison<T>(_expected:T, _actual:T):Bool {
		return true;
	}
}
