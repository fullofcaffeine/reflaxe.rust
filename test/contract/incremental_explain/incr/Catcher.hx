package incr;

/** Catches `Fault` by type; its Rust depends on `Fault`'s subclasses. Never edited. **/
class Catcher {
	public static function run():Int {
		try {
			throw new Fault();
		} catch (f:Fault) {
			return 1;
		}
		return 0;
	}
}
