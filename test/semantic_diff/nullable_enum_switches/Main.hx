// Switches over nullable enum values, returns inside try in a closure, and generic enum values without arguments (haxe_rust-q2d0).
enum abstract Level(Int) { var Low = 1; var High = 2; }
enum Color { Red; Blue; }
enum Gen<T> { Nil; One(v:T); }
class Main {
	static function name(l:Null<Level>):String { switch (l) { case Low: return "low"; case High: return "high"; case null: return "none"; } }
	static function guarded(f:Void->Int):Int->Int return i -> { try { return f() + i; } catch (e:String) { return -i; } };
	static function main() {
		Sys.println(name(Low) + name(High) + name(null));
		Sys.println(guarded(() -> 1)(2) + " " + guarded(() -> throw "x")(2));
		Sys.println(Std.string(-1.5) + " " + Std.string(-3) + " " + (-2.5));
		var unused:Null<Color> = null;
		var held:Dynamic = (Nil : Gen<Int>); Sys.println(held); // dynamic-usage-guard: allow the test holds untyped values
		held = One("s"); Sys.println(held);
	}
}
