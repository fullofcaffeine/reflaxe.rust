// `@:rustGeneric` bounds belong to the author; boxing needs a bound that they leave out.
class Main {
	@:rustGeneric("T: Clone")
	static function box<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return value;
	}

	static function main():Void {
		box(1);
	}
}
