/** Both bodies hold one span with two saved Dynamic actions (see `Boxes.two`). **/
class Base {
	public var n:Int;

	public function new(flag:Bool = true) {
		n = 1;
		Boxes.two(flag);
	}

	public function show(flag:Bool):Void {
		Boxes.two(flag);
	}
}
