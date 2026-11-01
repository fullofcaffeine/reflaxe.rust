package accesswarm;

class Target {
	public function new() {}

	function hidden():Int {
		return 7;
	}

	function untouched():Int {
		return 9;
	}

	public function inheritedValue():Int {
		return inheritedOnly();
	}

	public function replacedValue():Int {
		return overriddenOnly();
	}

	static function inheritedOnly():Int {
		return 11;
	}

	static function overriddenOnly():Int {
		return 13;
	}
}

#if access_probe
class Child extends Target {
	public function new() {
		super();
	}

	override public function replacedValue():Int {
		return 17;
	}
}
#else
/** Keeps a typed child in the warm request without emitting a Rust child module. */
@:keep extern class Child extends Target {}
#end
