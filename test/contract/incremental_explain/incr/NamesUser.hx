package incr;

/** Calls `Names.foo_bar`, whose Rust name depends on which other `Names` members are kept. Never edited. **/
class NamesUser {
	public static function use(names:Names):Int {
		return names.foo_bar();
	}
}
