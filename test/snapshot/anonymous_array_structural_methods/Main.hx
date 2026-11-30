class Main {
	static function main():Void {
		final iterated = ([1]:Iterable<Int>).iterator().next();
		final shifted = ([1]:{function shift():Null<Int>;}).shift();
		final mapped = ([1]:{function map<T>(convert:Int->T):Array<T>;}).map(value -> value + 1);
		final filtered = ([1, 2]:{function filter(keep:Int->Bool):Array<Int>;}).filter(value -> value == 2);
		final joined = ([1, 2]:{function join(separator:String):String;}).join(",");
		final filteredString = (["a"]:{function filter(keep:String->Bool):Array<String>;}).filter(_ -> true)[0];
		final mapSource = [1];
		final liveMapped = (mapSource:{function map<T>(convert:Int->T):Array<T>;}).map(value -> {
			if (value == 1)
				mapSource.push(2);
			return value;
		});
		final filterSource = [1];
		final liveFiltered = (filterSource:{function filter(keep:Int->Bool):Array<Int>;}).filter(value -> {
			if (value == 1)
				filterSource.push(2);
			return true;
		});
		Sys.println('${iterated}:${shifted}:${mapped[0]}:${filtered[0]}:${joined}:${filteredString}:${liveMapped.join(",")}:${liveFiltered.join(",")}');
	}
}
