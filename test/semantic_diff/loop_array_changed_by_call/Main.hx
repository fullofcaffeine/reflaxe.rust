class Acc {
	public var items:Array<Int> = [1, 2];
	public function new() {}
	public function sumWith(f:Int->Int):Int { var s = 0; for (i in items) s += f(i); return s; }
	public function grow() if (items.length < 6) items.push(items.length);
}
class Main {
	static var all:Array<Int> = [1, 2];
	static function add() if (all.length < 5) all.push(9);
	static function main() {
		var a = new Acc();
		Sys.println(a.sumWith(i -> { if (a.items.length < 5) a.items.push(10); return i; }));
		var held = a.items; var n = 0;
		for (x in held) { a.grow(); n += x; }
		Sys.println(n + " " + held.length);
		var m = 0; for (x in all) { add(); m += x; } Sys.println(m);
		var out = ""; for (x in held) { if (held.length > 3) a.items.pop(); out += x + ","; } Sys.println(out);
	}
}
