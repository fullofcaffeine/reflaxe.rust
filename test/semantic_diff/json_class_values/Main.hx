enum Shade { Dark; Rgb(r:Int, n:String); }
interface Named { function label():String; }
class Pt implements Named { var x:Int; public function new(x) this.x = x; public function label() return "pt" + x; }
class Deep extends Pt { var inner:Leaf = new Leaf(); public function new() super(3); }
class Leaf { public var s:Null<String>; public var f:Int->Int = v -> v; public function new() {} }
class Empty { public function new() {} }
class Box<T> { var value:T; public function new(v:T) value = v; }
class Tags { var tags:Array<String> = ["t", null]; public function new() {} public var size(get, never):Int; function get_size() return 9; }
class Untouched { public var n:Int; public function new(n) this.n = n; public function twice() return n * 2; }
typedef Row = {who:Named};
class Main {
	static function write(v:Dynamic) Sys.println(haxe.Json.stringify(v)); // dynamic-usage-guard: allow the program writes any value as JSON
	static function main() {
		Sys.println(haxe.Json.stringify(new Pt(1)));
		Sys.println(haxe.Json.stringify([new Pt(1), null]));
		Sys.println(haxe.Json.stringify({e: Dark}));
		Sys.println(haxe.Json.stringify([Rgb(1, "a"), Dark]));
		var row:Row = {who: new Pt(2)};
		Sys.println(haxe.Json.stringify(row));
		write(new Leaf()); write(new Empty()); write(new Box(4)); write(new Box("q")); write(new Box([1, 2])); write(new Box(new Pt(8))); write(new Box<Null<Int>>(null)); write(new Tags()); write(Dark);
		Sys.println(haxe.Json.stringify(new Tags(), (key, value) -> key == 1 ? "one" : value));
		Sys.println(haxe.Json.stringify(new Pt(5), null, "  "));
		var parsed:{x:Int} = haxe.Json.parse(haxe.Json.stringify(new Deep())); Sys.println(parsed.x);
		Sys.println(new Untouched(4).twice());
	}
}
