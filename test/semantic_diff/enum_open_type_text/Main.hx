enum E2<A, B> { L(a:A); R(b:B); None; }
class Main {
	static function show(d:Any) Sys.println(d);
	static function main() {
		Sys.println(L(1)); Sys.println(R("x")); Sys.println(Std.string(None)); Sys.println("t " + L([1, 2])); show(L(2.5));
		var list:Array<Any> = [L(1), R(true)]; Sys.println(list.length); Sys.println(Std.string(L(R(1)))); try throw L(7) catch (e:Any) Sys.println(e);
	}
}
