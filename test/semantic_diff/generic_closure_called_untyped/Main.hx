class Main {
	static function box<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return value;
	}
	static function lazy<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return box(() -> value);
	}
	static function applied<T>(f:T->T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return box(f);
	}
	static function main():Void {
		var one = lazy(1), text = lazy("t"), up = applied((s:String) -> s + "!"), twice = applied((n:Int) -> n * 2);
		Sys.println(Std.string(one()) + text() + up("x") + twice(4));
	}
}
