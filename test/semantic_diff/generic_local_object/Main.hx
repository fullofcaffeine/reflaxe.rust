class Slot<T> { public var v:T; public function new() {} public function put(x:T):Slot<T> { v = x; return this; } public function get():T return v; }
class Main {
	static function plain<U>(x:U):U { var s:Slot<U> = new Slot(); s.put(x); return s.get(); }
	static function direct<U>(x:U):Null<U> { var s:Slot<Null<U>> = new Slot(); s.put(x); return s.get(); }
	static function outer<U>(x:U):U return plain(x);
	static function made<U>(x:U):Slot<U> return new Slot<U>().put(x);
	static function held<U>(all:Array<U>):Int { var n = 0; for (x in all) if (made(x).get() != null) n++; return n; }
	static function main() { Sys.println(plain(1)); Sys.println(outer("o")); Sys.println(held([1, 2])); Sys.println(direct("x")); }
}
