package factslog;

/** Reads `Base`'s private field, so `Base` must declare it `pub(crate)` (not with `-D facts_no_access`). **/
@:access(factslog.Base)
class Other {
	public static function peek(base:Base):Int {
		#if facts_no_access
		return 0;
		#else
		return base.secret;
		#end
	}
}
