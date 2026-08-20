class Main {
	static function main():Void {
		final iterated = ([1]:Iterable<Int>).iterator().next();
		final shifted = ([1]:{function shift():Null<Int>;}).shift();
		final mapped = ([1]:{function map<T>(convert:Int->T):Array<T>;}).map(value -> value + 1);
		final filtered = ([1, 2]:{function filter(keep:Int->Bool):Array<Int>;}).filter(value -> value == 2);
		final joined = ([1, 2]:{function join(separator:String):String;}).join(",");
		Sys.println('${iterated}:${shifted}:${mapped[0]}:${filtered[0]}:${joined}');
	}
}
