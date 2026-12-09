package ledger;

class Base {
	public var d:Dynamic; // dynamic-usage-guard: allow fixture records Dynamic crossing effects per unit
	public var n:Int;

	public function new(seed:Int = 3) {
		n = seed;
		d = seed;
	}

	public function put(v:Int, extra:Dynamic = 7):Void { // dynamic-usage-guard: allow fixture records Dynamic crossing effects per unit
		d = v;
		if (extra != null)
			d = extra;
	}

	public function label():String {
		return "base";
	}
}
