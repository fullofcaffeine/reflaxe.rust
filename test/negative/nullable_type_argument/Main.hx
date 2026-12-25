class Cell<T> {
	public var value:T;

	public function new(make:Void->T)
		value = make();
}

class Main {
	static function twice(cell:Cell<Int>):Int
		return cell.value * 2;

	static function main() {
		// `Std.parseInt` gives a `Null<Int>`, so Haxe makes this a `Cell<Null<Int>>`.
		var cell = new Cell(() -> Std.parseInt("4"));
		Sys.println(twice(cell));
	}
}
