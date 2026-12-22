enum Wrap<T> {
	W(value:T);
}

@:rustStruct
final class Point {
	public final x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

// Each boxed copy of a struct value would be another object, also when the conversion is inside generic code.
class Main {
	static function box<T>(value:Wrap<T>):Dynamic { // dynamic-usage-guard: allow this test boxes an open type parameter
		return value;
	}

	static function main():Void {
		box(W(new Point(1)));
	}
}
