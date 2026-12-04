import rust.Vec;

class Bag {
	public var items(get, never):Vec<Int>;
	var stored:Vec<Int>;

	public function new() {
		stored = new Vec<Int>();
	}

	function get_items():Vec<Int>
		return stored;
}

class Main {
	static function main() {
		var b = new Bag();
		b.items.push(1);
	}
}
