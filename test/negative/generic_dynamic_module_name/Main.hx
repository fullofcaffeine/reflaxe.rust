class Main {
	static function box<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return value;
	}

	static function main():Void {
		box(new HxBox());
	}
}
