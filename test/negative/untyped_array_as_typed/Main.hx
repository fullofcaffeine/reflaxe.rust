/** `T` is `Int` because of the second argument, while the array has no element type. **/
class Main {
	static function size<T>(items:Array<T>, sample:T):Int
		return items.length;

	static function main() {
		var items:Array<Dynamic> = [1, "two"]; // dynamic-usage-guard: allow the untyped array this test is about
		Sys.println(size(items, 2));
	}
}
