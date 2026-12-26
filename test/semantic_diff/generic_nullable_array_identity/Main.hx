class P { public function new() {} public function toString() return "P"; }
class Main {
	static function n<U>(a:Array<Null<U>>):Int return a.length;
	static function pick<U>(a:Array<Null<U>>, d:U):Array<U> return [for (x in a) x == null ? d : x];
	static function w<T>(x:T):Array<T> return [x];
	static function f<U>(x:Null<U>):Array<Null<U>> return w(x);
	static function eq<U>(a:Array<Null<U>>, x:Null<U>):Bool return a[0] == x;
	static function keep<U>(a:Array<Null<U>>):Array<Null<U>> { var b = a; b.push(null); return a; }
	static function main() {
		Sys.println(n(["a", null]) + n([1, null])); Sys.println(pick([null, 1], 7)); Sys.println(pick([null, "a"], "z"));
		Sys.println(f("a")); Sys.println(f((null : Null<Int>))); Sys.println(f((null : Null<P>)).length);
		Sys.println(eq([null], null)); Sys.println(eq(["a"], "a")); Sys.println(eq([1], 2)); Sys.println(eq([null], "x"));
		var s:Array<Null<String>> = ["q"]; var t = keep(s); Sys.println(s.length + " " + s + (t == s)); var i:Array<Null<Int>> = [4]; keep(i); Sys.println(i);
	}
}
