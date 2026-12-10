package incr;

/**
	Every field is `final` and no step edits it, so `Coord` stays an inferred value struct. The test's late
	rejection phase rejects it with `-D reflaxe_rust_force_late_struct_rejection=incr.Coord`.
**/
class Coord {
	public final x:Int;
	public final y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}
}
