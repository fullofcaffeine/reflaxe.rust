class DormantConditionalTest {
	#if js
	@:rustTest
	public static function jsOnly():Bool {
		return true;
	}
	#end

	static var impossible:MissingDormantType;
}
