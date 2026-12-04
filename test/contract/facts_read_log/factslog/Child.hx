package factslog;

class Child extends Base {
	public function new(secret:Int) {
		super(secret);
		label = "child";
	}

	override public function describe():String {
		return "child:" + super.describe();
	}
}
