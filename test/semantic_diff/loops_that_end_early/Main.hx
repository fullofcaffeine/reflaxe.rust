class Main {
	static var keep:Array<Int>;
	static function leave(c:Bool, x:Bool):Int {
		var items = [for (i in 0...2) i];
		while (c) {
			keep = items;
			if (x) break;
			return 0;
		}
		items.push(3);
		return keep == null ? -1 : keep.length;
	}
	static function early(c:Bool, x:Bool):String {
		var items:Array<Null<Int>> = [1, null];
		while (c) {
			if (x) break;
			return "none";
		}
		var whole:Array<Null<Int>> = items;
		whole.push(4);
		return whole.map(v -> v == null ? "-" : "" + v).join(",");
	}
	static function found(rows:Array<Null<Int>>, wanted:Int):Array<Int> {
		var kept:Array<Null<Int>> = [];
		for (row in rows) {
			if (row == null) continue;
			if (row > wanted) break;
			kept.push(row);
		}
		return kept;
	}
	static function names(___:Int, __:Int, _:Int):Int return ___ * 100 + __ * 10 + _;
	static function main() {
		Sys.println(leave(false, false) + " " + leave(true, true) + " " + leave(true, false));
		Sys.println(early(true, true) + " " + early(false, true) + " " + early(true, false));
		Sys.println(found([1, null, 2, 5, 3], 4).join(","));
		Sys.println(names(1, 2, 3));
	}
}
