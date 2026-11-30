class Reader {
	public function new() {}

	public function read():Int {
		return new Branch().value;
	}
}

@:nativeGen
private class Root {
	public function new() {}
}

private class Branch extends Root {
	public var value:Int;

	public function new(value:Int = 42) {
		super();
		this.value = value;
	}
}

private class Leaf extends Branch {
	public function new() {
		super();
	}
}
