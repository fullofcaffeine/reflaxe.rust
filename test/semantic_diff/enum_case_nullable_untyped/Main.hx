enum Many<T> { One(v:T); Opt(v:Null<T>); }
class Main {
	static function many(m:Many<Dynamic>):String return switch m { case One(v): "one " + v; case Opt(v): "opt " + v + " " + (v == null); }; // dynamic-usage-guard: allow the program tests an enum that holds untyped values
	static function pick(c:Bool):Many<Dynamic> return c ? Opt([1]) : Opt(null); // dynamic-usage-guard: allow the program tests an enum that holds untyped values
	static function main() {
		Sys.println(many(One(1)));
		Sys.println(many(Opt(2)));
		Sys.println(many(Opt(null)));
		Sys.println(many(Opt("x")));
		var none:Null<Int> = null;
		var text:String = null;
		Sys.println(many(Opt(none)));
		Sys.println(many(Opt(text)));
		var any:Dynamic = 5; // dynamic-usage-guard: allow the program tests an enum that holds untyped values
		Sys.println(many(Opt(any)));
		any = null;
		Sys.println(many(Opt(any)));
		Sys.println(many(pick(true))); Sys.println(many(pick(false)));
		Sys.println(many((Opt(null):Many<Int>) == null ? One(1) : Opt(1.5)));
		var typed:Many<Int> = Opt(3);
		Sys.println(switch typed { case Opt(v): v + 1; case One(v): v; });
	}
}
