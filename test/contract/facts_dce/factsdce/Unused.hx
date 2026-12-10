package factsdce;

/** Imported by `Main` but never used, so `-dce full` removes it whole. **/
class Unused {
	public var count:Int = 0;

	public function new() {}

	public function bump():Int {
		return ++count;
	}
}
