/** Proves rustTest discovery honors Haxe's implicit current-directory classpath. */
class UnlinkedRustTests {
	@:rustTest
	public static function retainedFromImplicitRoot():Bool {
		return true;
	}
}
