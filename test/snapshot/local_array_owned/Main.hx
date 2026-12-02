/**
	Local arrays that never get a second name are plain Rust `Vec`s (haxe_rust-wmo1); every other local
	array keeps the shared runtime array. One function per admitted shape, then one per escape rule.
**/
/** An extern class is never emitted; its inline body's arrays are lowered at each call site. **/
extern class InlineHelper {
	static inline function lengthAfterPush(n:Int):Int {
		var values = [n];
		values.push(1);
		return values.length;
	}
}

/** Methods of an abstract are analyzed once even though Haxe lists their class twice. **/
abstract Pair(Int) from Int {
	public inline function new(value:Int)
		this = value;

	public function total():Int {
		var values = [this];
		values.push(this * 2);
		return values[0] + values[1];
	}
}

class Main {
	static function literalReadWrite():Int {
		var values = [1, 2, 3];
		values[0] = values[2] * 10;
		return values[0] + values.length;
	}

	static function emptyThenPush():Int {
		var values = [];
		values.push(4);
		var newLength = values.push(5);
		return newLength + values[1];
	}

	static function comprehensionAndLoop():Int {
		var squares = [for (n in 0...4) n * n];
		var total = 0;
		for (square in squares)
			total += square;
		return total;
	}

	static function writePastEnd():Int {
		var values = [1];
		values[3] = 4;
		return values.length + values[3];
	}

	static function pushWhileIterating():Int {
		var values = [1, 2];
		var seen = 0;
		for (value in values) {
			seen += value;
			if (values.length < 4)
				values.push(value * 10);
		}
		return seen;
	}

	static function stringElements():String {
		var words = ["a", "b"];
		words.push("c");
		return words[0] + words[2];
	}

	// Escapes: each array below keeps the shared runtime array.

	static function sum(values:Array<Int>):Int {
		var total = 0;
		for (value in values)
			total += value;
		return total;
	}

	static function escapesByAlias():Int {
		var values = [1];
		var alias = values;
		alias.push(2);
		return values.length;
	}

	static function escapesAsArgument():Int {
		var values = [1, 2];
		return sum(values);
	}

	static function escapesByCapture():Int {
		var values = [1];
		var count = function() return values.length;
		return count();
	}

	static function escapesByReturn():Array<Int> {
		var values = [1];
		return values;
	}

	static function escapesByCompoundAssignment():Int {
		var values = [1];
		values[0] += 1;
		return values[0];
	}

	static function escapesByOtherMethod():Int {
		var values = [1, 2];
		values.pop();
		return values.length;
	}

	static function main() {
		Sys.println(literalReadWrite());
		Sys.println(emptyThenPush());
		Sys.println(comprehensionAndLoop());
		Sys.println(writePastEnd());
		Sys.println(pushWhileIterating());
		Sys.println(stringElements());
		Sys.println(escapesByAlias());
		Sys.println(escapesAsArgument());
		Sys.println(escapesByCapture());
		Sys.println(escapesByReturn().length);
		Sys.println(escapesByCompoundAssignment());
		Sys.println(escapesByOtherMethod());
		Sys.println(InlineHelper.lengthAfterPush(5));
		Sys.println(new Pair(3).total());
	}
}
