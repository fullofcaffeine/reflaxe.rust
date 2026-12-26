class P { public var n = 2; public function new() {} }
class Main {
	static function ap<U>(f:Null<U>->Bool, x:Null<U>):Bool return f(x);
	static function mk<U>(d:U):Null<U>->U return x -> x == null ? d : x;
	static function main() {
		Sys.println(ap(function(s:Null<String>) return s == null, null)); Sys.println(ap((p:Null<P>) -> p != null && p.n == 2, new P())); Sys.println(ap((i:Null<Int>) -> i == 3, 3));
		Sys.println(mk("d")(null) + mk("d")("e")); Sys.println(mk(1)(null) + mk(1)(5));
	}
}
