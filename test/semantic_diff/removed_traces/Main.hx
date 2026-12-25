// `-D no-traces`, which the test runner always sets, removes every trace, also the last statement of a function.
class Main {
	static function last(n:Int):Void {
		Sys.println("before " + n);
		trace(n);
	}
	static function only(n:Int):Void trace(n);
	static function branch(n:Int):Void {
		if (n > 1) trace("big") else trace("small");
		for (i in 0...n) trace(i);
	}
	static function main() {
		last(1);
		only(2);
		branch(3);
		var log = function(s:String) { trace(s); };
		log("x");
		Sys.println("end");
		trace("last");
	}
}
