class P { public function new() {} public function toString() return "P"; }
enum C { R; G(n:Int); }
class Main {
	static function pick<U>(a:Array<Null<U>>, d:U):Array<U> return [for (x in a) x == null ? d : x];
	static function main() {
		Sys.println(pick([new P(), null], new P())); Sys.println(pick([R, null], G(1))); Sys.println(pick([[1], null], [2])); Sys.println(pick([1.5, null], 2.5));
		Sys.println(pick([() -> 1, null], () -> 2).length);
	}
}
