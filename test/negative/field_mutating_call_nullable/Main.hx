import rust.Vec;

class Bag {
	public var items:Null<Vec<Int>>;

	public function new() {
		items = new Vec<Int>();
	}
}

class Main {
	static function main() {
		var b = new Bag();
		b.items.push(1);
	}
}
