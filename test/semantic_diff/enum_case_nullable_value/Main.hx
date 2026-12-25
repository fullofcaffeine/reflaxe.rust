enum Many<T> { One(v:T); Opt(v:Null<T>); Two(a:Null<T>, b:Int); }
class Main {
	static function show<T>(m:Many<T>):String return switch m { case One(v): "one " + v; case Opt(null): "opt none"; case Opt(v): "opt " + v; case Two(a, b): "two " + a + " " + b; };
	static function wrap<T>(v:Null<T>):Many<T> return Opt(v);
	static function get<T>(m:Many<T>, d:T):T return switch m { case Opt(v) if (v != null): v; case One(v): v; case _: d; };
	static function text(m:Many<String>):String return switch m { case Opt(v): v == null ? "null!" : v.toUpperCase(); case One(v): v; case Two(a, _): a; };
	static function main() {
		var s:Many<String> = Opt("a");
		Sys.println(show(s)); Sys.println(text(s)); Sys.println(text(Opt(null))); Sys.println(text(Two("t", 1)));
		var n:Null<String> = null;
		Sys.println(text(Opt(n))); Sys.println(show(Opt(n)));
		var i:Many<Int> = Opt(3);
		Sys.println(switch i { case Opt(v): v + 1; case _: 0; });
		Sys.println(show(i)); Sys.println(show((Opt(null):Many<Int>)));
		Sys.println(get(wrap("w"), "d")); Sys.println(get(wrap((null:Null<String>)), "d")); Sys.println(get(wrap(4), 0));
		var l:Many<Array<Int>> = Opt([1, 2]);
		Sys.println(switch l { case Opt(v): v.length; case _: -1; });
		var f:String->Many<String> = Opt; Sys.println(text(f("fn")));
		Sys.println(Opt("p"));
	}
}
