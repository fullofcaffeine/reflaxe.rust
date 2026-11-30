/** A test-only module that the application does not reference. */
class UnlinkedRustTests {
	@:rustTest
	public static function retainedWithoutLink():Bool {
		return classify(RootFlag.On);
	}

	static function classify(value:RootFlag):Bool {
		return switch value {
			case On: true;
			case Off: false;
		};
	}
}

enum RootFlag {
	On;
	Off;
}
