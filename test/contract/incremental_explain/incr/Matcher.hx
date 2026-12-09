package incr;

/** A base class with a generic method; a later step changes the bounds its override in `StrictMatcher` needs. **/
class Matcher {
	public function new() {}

	public function same<T>(first:T, second:T):Bool {
		return true;
	}
}
