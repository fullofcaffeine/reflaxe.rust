/**
	A Rust closure has one type, so a function declared inside another one cannot have type parameters
	(haxe_rust-pc67). The message names the function and the way out: a static function.
**/
class Main {
	static function main() {
		function last<T>(items:Array<T>):T
			return items[items.length - 1];
		Sys.println(last([1, 2]) + last(["a"]));
	}
}
