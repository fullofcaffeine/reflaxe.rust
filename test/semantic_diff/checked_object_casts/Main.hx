// Casts between related classes and interfaces, and objects thrown as their parent.
interface Named { function name():String; }
interface Shown extends Named { function show():String; }
class Root implements Named { public function new() {} public function name():String return "root"; public function one():String return "r1"; }
class Mid extends Root implements Shown { override public function name():String return "mid"; override public function one():String return "m1"; public function show():String return "shown"; }
class Low extends Mid { override public function name():String return "low"; }
class Sq { public var n:Int = 1; public function new() {} public function toString():String return "sq"; }
class Pet { public var pet:Sq; public function new() {} }
class Main {
	static function f1(m:Mid):String return m.one();
	static function gen<T>(v:T):{v:T} return {v: v};
	static function attempt(name:String, f:Void->String):Void Sys.println(name + " " + (try f() catch (e:haxe.Exception) "failed"));
	static function main() {
		var plain:Root = new Root(); var mid:Root = new Mid();
		attempt("down ok", () -> cast(mid, Mid).one());
		attempt("down bad", () -> cast(plain, Mid).one());
		attempt("arg bad", () -> f1(cast(plain, Mid)));
		attempt("iface", () -> cast(mid, Named).name());
		attempt("iface shown", () -> cast(mid, Shown).show());
		attempt("iface bad", () -> cast(plain, Shown).show());
		var shown:Shown = new Low(); var named:Named = shown;
		attempt("child to parent iface", () -> cast(shown, Named).name());
		attempt("parent to child iface", () -> cast(named, Shown).show());
		attempt("unrelated", () -> { var d:Dynamic = new Sq(); return cast(d, Root).one(); }); // dynamic-usage-guard: allow the test casts an untyped value
		attempt("null", () -> { var r:Root = null; return cast(r, Mid) == null ? "null" : "value"; });
		Sys.println(gen(1).v + gen("a").v + gen(new Sq()).v);
		var b:Root = new Low();
		try throw b catch (e:Mid) Sys.println("caught " + e.name());
		try throw b catch (e:Low) Sys.println("caught low " + e.name());
		try { try throw (new Root() : Root) catch (e:Mid) Sys.println("wrong"); } catch (e:Root) Sys.println("root " + e.name());
	}
}
