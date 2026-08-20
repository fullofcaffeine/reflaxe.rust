class Main {
	static function main():Void {
		final values = new Window([1, 2, 3]).slice(1, 2).array();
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

	public function array():Array<T> {
		return this;
	}
}
