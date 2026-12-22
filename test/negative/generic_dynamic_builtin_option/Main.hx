import haxe.ds.Option;

// `haxe.ds.Option` is Rust's own `Option`, which `Null<T>` also uses with another conversion to Dynamic.
class Main {
	static function box<T>(value:T):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return value;
	}

	static function main():Void {
		box(Some(1));
	}
}
