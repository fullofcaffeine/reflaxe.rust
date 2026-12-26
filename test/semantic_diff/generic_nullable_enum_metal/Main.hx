enum E<T> { A(v:Array<Null<T>>); B(v:Null<T>); }
class Main {
	static function make<T>(x:Null<T>):E<T> return A([x, null]);
	static function size<T>(e:E<T>):Int return switch e { case A(v): var n = 0; for (x in v) if (x != null) n++; n; case B(x): x == null ? -1 : 1; }
	static function d<U>(a:Array<Null<U>>):Dynamic return a; // dynamic-usage-guard: allow the test boxes a generic array
	static function str<U>(a:Array<Null<U>>):String return Std.string(a);
	static function main() {
		switch (A([null, "x"])) { case A(v): Sys.println(v[0] == null); case _: }
		Sys.println(size(make("a")) + size(make((null : Null<String>))) + size(make(4)) + size(B("b")) + size(B((null : Null<Int>))));
		Sys.println(d(["a", null])); Sys.println(d([1, null])); Sys.println(str(["b", null])); Sys.println(str([2.5, null])); Sys.println("" + make("m"));
	}
}
