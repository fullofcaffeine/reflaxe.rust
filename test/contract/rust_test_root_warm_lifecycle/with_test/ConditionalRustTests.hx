/** Proves discovery follows Haxe's active preprocessor branch. */
class ConditionalRustTests {
	#if js
	static var impossible:MissingJsOnlyType;
	#elseif (rust_test_variant == "active")
	@:rustTest
	public static function retainedFromActiveElseif():Bool {
		return true;
	}
	#else
	static var impossibleWithoutTestBuild:MissingOrdinaryType;
	#end
}
