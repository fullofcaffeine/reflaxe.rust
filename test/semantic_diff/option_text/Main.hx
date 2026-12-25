import haxe.ds.Option;
using Type;
enum Shape { Dot; Box(o:Option<Int>); }
class Main {
	static function find(n:Int):Option<String> return n > 0 ? Some("v" + n) : None;
	static function main() {
		var a:Option<Int> = Some(12);
		var b:Option<Int> = None;
		Sys.println(a); Sys.println(b);
		Sys.println("t " + a + " " + b);
		Sys.println(Std.string(find(1)) + Std.string(find(0)));
		Sys.println([a, b]);
		Sys.println({o: a});
		Sys.println(Box(a)); Sys.println(Box(b));
		var d:Dynamic = a; // dynamic-usage-guard: allow an Option kept as an untyped value is part of this test
		Sys.println(d);
		var back:Option<Int> = d;
		Sys.println(switch back { case Some(v): v; case None: -1; });
		var nested:Option<Option<Int>> = Some(b);
		Sys.println(nested);
		Sys.println(a.equals(Some(12)));
		var missing:Option<Array<Int>> = Some([1, 2]);
		Sys.println(missing);
	}
}
