enum Opt<T> { None; Some(v:T); }
class Box { public function new() {} public function id<T>(v:T):T return v; public function show<T>(o:Opt<T>):String return o.match(None) ? "none" : "some"; }
/** Generic calls whose arguments do not name the type parameter, or give it a null (haxe_rust-5fyr). **/
class Main {
	static function id<T>(v:T):T return v;
	static function second<A, B>(a:A, b:B):B return b;
	static function show<T>(o:Opt<T>):String return switch (o) { case None: "none"; case Some(v): "some " + v; }
	static function size<T>(items:Array<T>):Int return items.length;
	static function get<T>(f:Void->T):T return f();
	static function main() {
		Sys.println(show((None : Opt<Int>)));
		Sys.println(show(Some(1)));
		Sys.println(size(([] : Array<Int>)));
		var box = new Box();
		Sys.println(box.show((None : Opt<Int>)));
		try { get(() -> { if (true) throw "x"; return 1; }); } catch (e:String) Sys.println(e);
		var none:Null<Int> = null;
		var text:Null<String> = null;
		Sys.println(id(none) == null);
		Sys.println(id(text) == null);
		Sys.println(box.id(none) == null);
		var given:Null<Int> = id(null);
		Sys.println(given == null);
		var same:Null<String> = id(null);
		Sys.println(same == null);
		var last:Null<Int> = second("a", null);
		Sys.println(last == null);
		none = 4;
		Sys.println(id(none) + 1);
		Sys.println(second(none, "b"));
	}
}
