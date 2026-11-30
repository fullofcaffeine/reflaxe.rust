class InlineConditionalRustTests {
	#if (rust_test_variant == "active") @:rustTest public static function retainedInline():Bool return true; #end
	#if rust_test.feature @:rustTest public static function retainedDottedDefine():Bool return true; #end
	#if .5_f64 @:rustTest public static function retainedNumericLiteral():Bool return true; #end
}
