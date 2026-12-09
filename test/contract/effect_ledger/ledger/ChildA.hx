package ledger;

class ChildA extends Base {
	public function new() {
		super(1);
	}

	override public function label():String {
		return "a";
	}
}
