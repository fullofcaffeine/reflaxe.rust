package ledger;

/** Inferred as a value struct: final, only final Int fields, never stored as Dynamic. **/
final class Point {
	public final x:Int;
	public final y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}
}
