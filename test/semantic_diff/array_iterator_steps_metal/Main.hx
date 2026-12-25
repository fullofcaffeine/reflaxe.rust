class Main { static function each(a:Array<Int>) return a.iterator();
	static function main() { var it = each([4, 5, 6]); Sys.println(it.next()); while (it.hasNext()) { var v = it.next(); if (v == 5) break; } Sys.println(it.hasNext()); Sys.println(it.next()); Sys.println(it.hasNext()); var k = [9, 8].keyValueIterator(); var p = k.next(); Sys.println(p.key + p.value); } }
