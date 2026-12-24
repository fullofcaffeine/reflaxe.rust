import haxe.ds.Option;
enum Box<T> { Full(v:T); Pair(a:T, b:T); Empty; }
class Main {
	static function render(o:Option<Dynamic>):String return switch o { case Some(v): "some " + v; case None: "none"; }; // dynamic-usage-guard: allow a case that becomes an untyped one is the subject of this test
	static function box(b:Box<Dynamic>):String return switch b { case Full(v): "full " + v; case Pair(a, b): a + "," + b; case Empty: "empty"; }; // dynamic-usage-guard: allow a case that becomes an untyped one is the subject of this test
	static function main() {
		Sys.println(render(Some(12))); Sys.println(render(Some("x"))); Sys.println(render(None));
		Sys.println(box(Full(1.5))); Sys.println(box(Pair("a", "b"))); Sys.println(box((Empty : Box<Int>)));
		var o:Option<Dynamic> = Some([1, 2]); Sys.println(render(o)); var list:Array<Option<Dynamic>> = [Some(1), Some("two"), None]; for (item in list) Sys.println(render(item)); // dynamic-usage-guard: allow a case that becomes an untyped one is the subject of this test
		var n:Option<Null<Int>> = Some(3); switch n { case Some(v): Sys.println(v); case None: }
		var f:Box<Float> = Full(3); switch f { case Full(v): Sys.println(v / 2); case _: }
	}
}
