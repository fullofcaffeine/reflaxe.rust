/**
	Haxe replaces a small local array whose elements are never accessed dynamically with one scalar
	local per element (`var a_0; var a_1; a_0 = 1; a_1 = 2;`). When nothing reads those locals the
	compiler must still declare them, or the remaining assignments name nothing and the crate fails to
	compile (haxe_rust-95vj).
**/
class Main {
	static function sideEffect(value:Int):Int {
		Sys.println("evaluated " + value);
		return value;
	}

	static function choose():Bool {
		return Sys.args().length == 0;
	}

	static function main() {
		var n = 3;

		// Only the length is used: every split local is assigned but never read.
		var lengthOnly = [1, 2];
		Sys.println(lengthOnly.length + n);

		// Element initializers with side effects must still run, in order.
		var effects = [sideEffect(10), sideEffect(20), sideEffect(30)];
		Sys.println(effects.length);

		// Elements read through constant indexes: the split locals are read.
		var pair = [4, 5];
		Sys.println(pair[0] * 10 + pair[1]);

		// Mixed: one element read, the others only assigned.
		var mixed = [7, 8, 9];
		Sys.println(mixed[1] + mixed.length);

		// String elements.
		var words = ["alpha", "beta"];
		Sys.println(words.length);

		// A split array inside a loop body.
		var round = 0;
		while (round < 2) {
			var perRound = [round, round + 1];
			Sys.println(perRound.length + round);
			round++;
		}

		// A declaration-only local assigned on both branches and never read.
		var unread:Int;
		if (choose())
			unread = 1;
		else
			unread = 2;

		// A never-read local that only a closure writes (cell-backed storage).
		var flag = 0;
		var setFlag = function() {
			flag = 1;
		};
		setFlag();
		Sys.println("done");
	}
}
