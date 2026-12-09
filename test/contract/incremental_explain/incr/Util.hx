package incr;

/** Edited by the body-edit and private-access steps; uses the typedef `Pair`. **/
class Util {
	public static function compute(box:Box):Int {
		var pair:Pair = {a: 1, b: 2};
		return pair.a + Std.int(pair.b);
	}
}
