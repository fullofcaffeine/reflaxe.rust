import haxe.ds.Option;
typedef Node = {value:Int, next:Null<Node>};
class Main {
	static function box<T>(value:T):Dynamic return value; // dynamic-usage-guard: allow the untyped value this test is about
	static function lazy<T>(value:T):Dynamic return box(() -> value); // dynamic-usage-guard: allow the untyped value this test is about
	static function first(rows:Array<Null<Int>>):Int {
		for (row in rows.copy()) return row == null ? -1 : row;
		return rows.length;
	}
	static function main() {
		var node:Node = {value: 1, next: null};
		var plain:Dynamic = lazy(node); // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(plain().value);
		var nullable:Dynamic = lazy((node : Null<Node>)); // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(nullable().value);
		var some:Dynamic = lazy({held: Some(2)}); // dynamic-usage-guard: allow the untyped value this test is about
		var none:Dynamic = lazy({held: (3 : Null<Int>)}); // dynamic-usage-guard: allow the untyped value this test is about
		Sys.println(some().held + " " + none().held);
		Sys.println(first([]) + " " + first([null]) + " " + first([4, 5]));
	}
}
