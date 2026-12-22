import rust.Borrow;

// A borrowed Rust reference cannot become Dynamic inside generic code. The error is at the call that passes it.
class Main {
	static function box<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return value;
	}

	static function main():Void {
		var number = 1;
		Borrow.withRef(number, borrowed -> {
			box(borrowed);
		});
	}
}
