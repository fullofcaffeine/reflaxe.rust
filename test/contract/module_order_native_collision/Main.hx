class Main {
	static function main() {
		var native = new rust.Vec<Int>();
		native.push(1);
		var mine = new Vec(3);
		trace(mine.len());
	}
}
