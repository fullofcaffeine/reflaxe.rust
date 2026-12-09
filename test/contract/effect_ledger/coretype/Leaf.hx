class Leaf extends Mid {
	public function new() {
		super();
	}

	override public function get():Opaque {
		throw "leaf";
	}
}
