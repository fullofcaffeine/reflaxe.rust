// A closure whose type mentions a type parameter has no single conversion to Dynamic.
class Main {
	static function box<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return value;
	}

	static function lazy<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return box(() -> value);
	}

	static function main():Void {
		lazy(1);
	}
}
