import haxe.ds.Option;
abstract Wrapped<T>(Option<T>) from Option<T> {}
class Main {
	static function box<T>(value:T):Dynamic return value; // dynamic-usage-guard: allow the untyped value this test is about
	static function lazy<T>(value:T):Dynamic return box(() -> value); // dynamic-usage-guard: allow the untyped value this test is about
	static function main() {
		var option:Wrapped<Int> = Some(5);
		Sys.println(box(option));
		var closed:Dynamic = lazy(option); // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(closed());
		var plain:Dynamic = lazy(Some(4)); // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(plain());
	}
}
