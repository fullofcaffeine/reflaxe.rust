class Widget { public final id:Int; public function new(i) id = i; }
class Label extends Widget {}
class Big extends Label {}
class Plain { public function new() {} }
interface Named {} class Tag implements Named { public function new() {} }
class Main { static function count(a:Array<Widget>, c:Class<Widget>) { var n = 0; for (w in a) if (Std.isOfType(w, c)) n++; return n; }
	static function check(v:Dynamic, t:Dynamic):Bool return Std.isOfType(v, t); // dynamic-usage-guard: allow a class held in an untyped variable
	static function main() { var a = [new Widget(1), new Label(2), new Big(3)]; Sys.println(count(a, Label) + " " + count(a, Widget) + " " + count(a, cast Big)); var c:Class<Dynamic> = Plain; Sys.println(Std.isOfType(new Plain(), c)); Sys.println(Std.isOfType(a[1], c)); Sys.println(check(new Big(1), Label) + " " + check(new Tag(), Named) + " " + check("s", String) + " " + check([1], Array) + " " + check(null, Label)); } } // dynamic-usage-guard: allow a class held in an untyped variable
