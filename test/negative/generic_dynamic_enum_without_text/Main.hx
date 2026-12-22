enum Wrap<T> {
	W(value:T);
}

// A function has no Haxe text in generated Rust, so an enum holding one cannot pass through a boxed type parameter.
class Main {
	static function box<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return value;
	}

	static function through<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return box(value);
	}

	static function main():Void {
		through(W(function(i:Int) return i));
	}
}
