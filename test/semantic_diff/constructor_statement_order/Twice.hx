/** The same field set twice, and a value read between two calls that change it. **/
class Twice {
	public var last:Int;
	public var between:Int;
	public var first:Int;

	public function new() {
		first = Main.Log.note("first");
		between = Main.Log.n;
		last = Main.Log.note("one");
		last = Main.Log.note("two");
	}
}
