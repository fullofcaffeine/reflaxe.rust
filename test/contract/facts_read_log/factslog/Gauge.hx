package factslog;

/**
	Fixture for the `stored-field` question. `level` needs its own Rust field only if some emitted code
	reads or writes the stored value; the getter never does. Subclass `Filler`, another module, writes it
	in `fill`, except under `facts_no_store`. `Gauge` itself is never edited.
**/
class Gauge {
	public var level(get, null):Int;

	public function new() {}

	function get_level():Int {
		return 7;
	}

	/** `Filler` declares another default, so this trait has a function that gives the default of the object's class. **/
	public function step(count:Int = 1):Int {
		return count;
	}
}
