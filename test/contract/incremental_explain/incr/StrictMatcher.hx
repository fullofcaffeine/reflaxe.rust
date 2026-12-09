package incr;

/** Overrides `Matcher.same`; the trait `Matcher`'s Rust declares merges this override's generic bounds. **/
class StrictMatcher extends Matcher {
	public function new() {
		super();
	}

	override public function same<U>(first:U, second:U):Bool {
		return true;
	}
}
