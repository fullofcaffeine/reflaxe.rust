class Slot { public var any:Dynamic; public var maybe:Null<Int>; public var real:Float = 0; public static var shared:Dynamic; public static var opt:Null<Int>; public function new() {} } // dynamic-usage-guard: allow the program checks untyped values
class Main {
	static function main() {
		var s = new Slot();
		var a:Dynamic = (s.any = 3); Sys.println(a + " " + s.any); // dynamic-usage-guard: allow the program checks untyped values
		var b = (s.maybe = 4); Sys.println(b == null ? "none" : "some " + b);
		var c = (s.real = 2); Sys.println(c / 4);
		var d:Dynamic = (Slot.shared = "st"); Sys.println(d + Slot.shared); // dynamic-usage-guard: allow the program checks untyped values
		var e = (Slot.opt = 6); Sys.println(e == null ? "none" : "some " + e);
		var any:Array<Dynamic> = [1]; var f:Dynamic = (any[0] = "in"); Sys.println(f + " " + any[0]); // dynamic-usage-guard: allow the program checks untyped values
		var some:Array<Null<Int>> = [null]; var g = (some[0] = 8); Sys.println(g == null ? "none" : "some " + g);
		var reals:Array<Float> = [0]; var h = (reals[0] = 3); Sys.println(h / 2);
		var l:Dynamic = null; var i:Dynamic = (l = 5); Sys.println(i + " " + l); // dynamic-usage-guard: allow the program checks untyped values
		var m:Null<Int> = null; var j = (m = 5); Sys.println((j == null) + " " + m);
		var rec:{v:Null<Int>, w:Dynamic} = {v: null, w: null}; var k = (rec.v = 1); var q:Dynamic = (rec.w = 2); Sys.println((k == null) + " " + q); // dynamic-usage-guard: allow the program checks untyped values
	}
}
