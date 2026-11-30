class Main {
	static function main():Void {
		final values = new Window([1, 2, 3])
			.mapValues()
			.filterValues()
			.slice(0, 1)
			.array();
		Sys.println(values[0]);
	}
}

private abstract Window<T>(Array<T>) {
	public inline function new(values:Array<T>) {
		this = values;
	}

	public function slice(position:Int, ?end:Int):Window<T> {
		return new Window(this.slice(position, end));
	}

	public function mapValues():Window<T> {
		return new Window((this:{function map<S>(convert:T->S):Array<S>;}).map(value -> value));
	}

	public function filterValues():Window<T> {
		return new Window((this:{function filter(keep:T->Bool):Array<T>;}).filter(_ -> true));
	}

	public function array():Array<T> {
		return this;
	}
}
