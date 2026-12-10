package reuse;

/** An ordinary class with a body that the test never edits, so its saved capture is reused. **/
class Helper {
	public static function half(value:Int):Int {
		return Std.int(value / 2);
	}
}
