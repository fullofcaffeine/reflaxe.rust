abstract Bag(Array<String>) from Array<String> { public function iterator() return this.iterator(); }
class Shelf { final items:Array<Int>; public function new(i) items = i; public function iterator() return items.iterator(); }
class Main { static function each(a:Array<Int>) return a.iterator();
	static function main() { var b:Bag = ["x", "y"]; for (s in b) Sys.println(s); for (i in new Shelf([1, 2, 3])) { if (i == 2) continue; Sys.println(i); } var n = 0; for (v in each([4, 5])) n += v; Sys.println(n); for (_ in each([1, 1])) n++; Sys.println(n); var all = [for (v in new Shelf([7, 8])) v * 2]; Sys.println(all); } }
