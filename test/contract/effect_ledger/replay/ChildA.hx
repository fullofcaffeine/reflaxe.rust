/** Replays `Base`'s constructor and method bodies. **/
class ChildA extends Base {
	public function new() {
		super(false);
	}

	override public function show(flag:Bool):Void {
		super.show(false);
	}
}
