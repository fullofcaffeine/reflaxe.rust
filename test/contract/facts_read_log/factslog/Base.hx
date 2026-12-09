package factslog;

class Base {
	public var label:String;
	var secret:Int;

	public function new(secret:Int) {
		this.secret = secret;
		label = "base";
	}

	public function describe():String {
		return label + secret;
	}
}
