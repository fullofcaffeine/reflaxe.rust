class Main {
	static function main():Void {
		final values = new Window([1, 2, 3])
			.mapValues(value -> value + 1)
			.array();
		Sys.println(values.join(","));

		final projector:Projector<Int, String> = new Projector([4, 5]);
		final labels = projector.project(value -> Std.string(value) + "!");
		Sys.println(labels.join(","));

		final rendered = new Window([6, 7]).mapTo(value -> "#" + value);
		Sys.println(rendered.join(","));

		final phantom:PhantomWindow<Int, String> = new PhantomWindow([8, 9]);
		final shifted = phantom.mapValues(value -> value + 1);
		Sys.println(shifted.join(","));
	}
}

private abstract PhantomWindow<Value, Marker>(Array<Value>) {
	public inline function new(values:Array<Value>) {
		this = values;
	}

	public function mapValues(convert:Value->Value):Array<Value> {
		return (this:{function map<Result>(convert:Value->Result):Array<Result>;}).map(convert);
	}
}

private abstract Projector<Source, Target>(Array<Source>) {
	public inline function new(values:Array<Source>) {
		this = values;
	}

	public function project(convert:Source->Target):Array<Target> {
		return (this:{function map<Result>(convert:Source->Result):Array<Result>;}).map(convert);
	}
}

private abstract Window<T>(Array<T>) {
	public inline function new(values:Array<T>) {
		this = values;
	}

	public function mapValues(convert:T->T):Window<T> {
		return new Window((this:{function map<S>(convert:T->S):Array<S>;}).map(convert));
	}

	public function mapTo<Result>(convert:T->Result):Array<Result> {
		return (this:{function map<S>(convert:T->S):Array<S>;}).map(convert);
	}

	public function array():Array<T> {
		return this;
	}
}
