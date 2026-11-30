/** Proves that rustTest metadata retains its method without an application reachability call. */
class UnlinkedRustTests {
	@:rustTest
	public static function retainedWithoutLink():Bool {
		return true;
	}
}
