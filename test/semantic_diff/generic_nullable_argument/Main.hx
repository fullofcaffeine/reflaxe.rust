/**
	Generic calls that worked before generic code could box its values (haxe_rust-foaf) and must keep
	working: a nullable argument read again after the call, an author's own Rust bounds on a function
	that never boxes, and a generic enum boxed under bounds that promise neither text nor equality.
**/
enum Wrap<T> {
	W(v:T);
	Empty;
}

class Main {
	static function one<T>(v:T):Int {
		return 1;
	}

	static function box<T>(v:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return v;
	}

	static function optional(v:Null<String>):Int {
		return v == null ? 0 : 1;
	}

	@:rustGeneric("T: std::fmt::Debug")
	static function show<T>(v:T):String {
		return "v=" + v;
	}

	@:rustGeneric("T: Clone + Send + Sync + 'static")
	static function wrap<T>(v:T):Dynamic { // dynamic-usage-guard: allow this test boxes a generic enum under explicit bounds
		return W(v);
	}

	static function main():Void {
		var text:Null<String> = "m";
		Sys.println(one(text) + one(text) + " " + (text == null));
		Sys.println(optional(text) + optional(text) + " " + (text == null));
		var boxed:Dynamic = box(text); // dynamic-usage-guard: allow this test boxes a nullable string
		Sys.println((boxed == null) + " " + (box(text) == null) + " " + (text == null));
		var numbers = ["a" => 1];
		var number = numbers.get("a");
		Sys.println(show(number) + " " + number);
		Sys.println((wrap(1) == null) + " " + Std.isOfType(wrap(1), Wrap) + " " + (wrap(function(x:Int) return x) == null));
	}
}
