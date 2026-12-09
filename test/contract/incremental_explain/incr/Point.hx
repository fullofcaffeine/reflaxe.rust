package incr;

/** Every field is `final`, so `Point` is inferred as a value struct until a step stores one in a `Dynamic`. **/
class Point {
	public final x:Int;
	public final y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}
}
