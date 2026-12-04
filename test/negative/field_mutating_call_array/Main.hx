import rust.Vec;

class Main {
	static function fill(rows:Array<Vec<Int>>):Void {
		rows[0].push(1);
	}

	static function main() {
		fill([new Vec<Int>()]);
	}
}
