import rust.Result;
import rust.Vec;
import rust.process.CurrentProcess;

class Main {
	static function next(expected:Int):Int {
		switch CurrentProcess.writeStdout(Vec.of(["0".code + expected])) {
			case Ok(_):
			case Err(_): fail();
		}
		return "0".code + expected;
	}

	static function pair<T>(left:T, right:T):Vec<T> {
		return Vec.of([left, right]);
	}

	static function write(values:Vec<Int>):Void {
		switch CurrentProcess.writeStdout(values) {
			case Ok(_):
			case Err(_): fail();
		}
	}

	static function fail():Void {
		CurrentProcess.exit(1);
	}

	static function main() {
		final empty:Vec<Int> = Vec.of([]);
		final one = Vec.of(["7".code]);
		final ordered = Vec.of([next(1), next(2), next(3)]);
		final _generic = pair("left", "right");

		write(empty);
		write(one);
		write(ordered);
		write(Vec.of(["\n".code]));
	}
}
