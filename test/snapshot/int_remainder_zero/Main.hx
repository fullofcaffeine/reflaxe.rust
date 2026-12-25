/**
	`x % 0` of two whole numbers has no whole result. It throws an exception that the program can catch.

	This is a snapshot and not a comparison with the interpreter, which gives a number outside `Int` (NaN) here.
**/
class Main {
	static function rest(left:Int, right:Int):Int
		return left % right;

	static function main() {
		Sys.println(rest(7, 3));
		Sys.println(rest(-7, 3));
		Sys.println(rest(-2147483648, -1));
		try {
			Sys.println(rest(7, 0));
		} catch (e:haxe.Exception) {
			Sys.println("caught " + e.message);
		}
		var items:Array<Int> = [];
		var index = 4;
		try {
			index %= items.length;
		} catch (e:String) {
			Sys.println("text " + e + ", index " + index);
		}
		// A literal divisor needs no test.
		Sys.println(index % 3);
	}
}
