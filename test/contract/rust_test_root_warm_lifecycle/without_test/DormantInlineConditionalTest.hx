class DormantInlineConditionalTest {
	#if js @:rustTest public static function jsOnly():Bool return true; #end
	#if missing.feature @:rustTest public static function missingFeatureOnly():Bool return true; #end

	static var impossible:MissingInlineDormantType;
}
