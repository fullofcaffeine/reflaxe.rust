package typeusage;

/** Declarations of every kind that `typeusage.Subject` refers to (TypeUsageTrackerContract). **/
interface Named {
	function name():String;
}

class Base {
	public function new() {}
}

enum Color {
	Red;
	Green;
}

typedef Pair = {left:Int, right:String};

abstract Meters(Float) from Float to Float {}

enum abstract Mode(Int) {
	var On = 1;
	var Off = 0;
}

function twice(value:Int):Int
	return value * 2;

private class Helper {
	public static function make():Int
		return 1;
}

class Kinds {
	public static function helper():Int
		return Helper.make();
}
