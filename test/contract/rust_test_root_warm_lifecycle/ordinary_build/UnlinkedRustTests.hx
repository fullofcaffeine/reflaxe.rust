/** This test module must remain outside an ordinary generated crate. */
class UnlinkedRustTests {
	static var impossible:MissingOrdinaryType;

	@:rustTest
	public static function testBuildOnly():Bool {
		return true;
	}
}
