package incr;

/** Takes a `Point`; its Rust depends on whether `Point` is a value struct. Never edited. **/
class Holder {
	public static function sum(p:Point):Int {
		return p.x + p.y;
	}
}
