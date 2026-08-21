class GenericChild extends GenericBase {
	public function new() {
		super();
	}

	override public function childComparison<U>(expected:U, actual:U):Bool {
		return expected != actual;
	}
}
