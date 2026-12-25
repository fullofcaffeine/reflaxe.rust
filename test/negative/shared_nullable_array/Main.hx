class Main {
	static function sum(values:Array<Int>):Int {
		return values.length;
	}

	static function main() {
		var kept:Array<Null<Int>> = [1, null];
		Sys.println(sum(kept));
		Sys.println(kept.length);
	}
}
