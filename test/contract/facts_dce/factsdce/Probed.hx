package factsdce;

/** `extra` survives dead-code elimination only while `Other` assigns it. **/
class Probed {
	public var kept:Int;
	public var extra:Int;

	public function new() {
		kept = 1;
	}
}
