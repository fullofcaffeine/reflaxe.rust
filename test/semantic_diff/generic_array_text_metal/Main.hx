enum Color { Red; Rgb(r:Int); }
class P { public var n:Int; public function new(n) this.n = n; public function toString() return "P" + n; }
class Box<T> { var v:T; public function new(v:T) this.v = v; public function text():String return Std.string(v); public function join():String return "<" + v + ">"; }
class Main { static function show<U>(u:U):String return Std.string(u);
	static function main() {
		Sys.println(new Box([Red, Rgb(1)]).text()); Sys.println(new Box([Rgb(2)]).join()); var a:Array<Null<Int>> = [1, null]; Sys.println(new Box(a).text()); Sys.println(new Box(a).join());
		Sys.println(new Box([1.5]).text()); Sys.println(new Box(["a"]).text()); Sys.println(new Box([[1], [2, 3]]).text()); Sys.println(new Box([true]).text()); Sys.println(new Box([new P(1)]).text());
		var f:Array<Null<Float>> = [null, 2.5]; Sys.println(new Box(f).text()); var c:Array<Null<Color>> = [null, Red]; Sys.println(new Box(c).text()); Sys.println(show([Red])); Sys.println(show(a)); Sys.println(show([[Red]])); Sys.println(show([["x"]])); Sys.println(show([new P(2)])); var b:Null<Bool> = null; Sys.println(show([b]));
	} }
