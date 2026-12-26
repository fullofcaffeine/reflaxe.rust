import haxe.ds.Option;

/** In metal, `() -> Option<Int>` and `() -> Null<Int>` are one Rust type, so untyped code cannot tell `None` from null. **/
class Main {
	static function box<T>(value:T):Dynamic // dynamic-usage-guard: allow the untyped value this test is about
		return value;

	static function lazy<T>(value:T):Dynamic // dynamic-usage-guard: allow the untyped value this test is about
		return box(() -> value);

	static function main() {
		var option = lazy(Some(2));
		var nullable = lazy((null : Null<Int>));
		Sys.println(option() + " " + nullable());
	}
}
