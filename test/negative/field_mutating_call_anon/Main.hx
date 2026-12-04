import rust.Vec;

class Main {
	static function fill(o:{values:Vec<Int>}):Void {
		o.values.push(1);
	}

	static function main() {
		fill({values: new Vec<Int>()});
	}
}
