package factsdce;

/** `callback` (a function, which Rust cannot derive `Debug` for) survives only while `Other` sets it. **/
class Inner {
	public var id:Int;
	public var callback:Void->Void;

	public function new() {
		id = 1;
	}
}
