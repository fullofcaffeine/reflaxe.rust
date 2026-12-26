interface Scribe { function line(a:Int, b:Int):Int; function best():Null<Int>; }
class Pen implements Scribe { public var out:Array<String> = []; public function new() {} public function line(a:Int, b:Int):Int { out.push("l" + a + b); return a + b; } public function best():Null<Int> return out.length; }
typedef Liner = { function line(a:Int, b:Null<Int>):Null<Int>; }
typedef Best = { function best():Int; }
class Shape { public function new() {} public function measure(pen:Pen, ?k:Int):Int return 0; }
class Lab extends Shape { override function measure(pen, ?k) return pen.line(1, k == null ? 0 : k); }
class Main {
	static function use(l:Liner, k:Null<Int>):Null<Int> return l.line(1, k);
	static function top(b:Best):Int return b.best() + 1;
	static function main() {
		var p = new Pen(); var s:Shape = new Lab(); Sys.println(s.measure(p) + s.measure(p, 7)); Sys.println(use(p, 4)); Sys.println(top(p));
		var i:Scribe = p; Sys.println(use(i, 5)); Sys.println(top(i)); Sys.println(p.out.join(","));
	}
}
