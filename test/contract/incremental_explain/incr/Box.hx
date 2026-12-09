package incr;

/** Later steps read `secret` from another class and `label` through a `Dynamic`; `Box` is never edited. **/
class Box {
	public var label:String;

	var secret:Int;

	public function new(secret:Int) {
		this.secret = secret;
		label = "box";
	}
}
