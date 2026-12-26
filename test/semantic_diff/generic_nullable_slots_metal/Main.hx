enum Color { Red; Green; }
class Slot<T> { public var v:T; public function new() {} public function put(x:T):Slot<T> { v = x; return this; } public function get():T return v; }
class Main {
	static function make<T>():Slot<T> return new Slot<T>();
	static function mk2<U>():Slot<Null<U>> return make();
	static function direct<U>(x:U):Null<U> { var s:Slot<Null<U>> = new Slot(); s.put(x); return s.get(); }
	static function main() {
		var s:Slot<Null<String>> = mk2(); s.put("a"); Sys.println(s.get()); s.put(null); Sys.println(s.get());
		var c:Slot<Null<Color>> = mk2(); c.put(Red); Sys.println(c.get()); c.put(null); Sys.println(c.get() == null);
		var i:Slot<Null<Int>> = mk2(); i.put(4); Sys.println(i.get()); i.put(null); Sys.println(i.get());
		Sys.println(direct("x")); Sys.println(direct(Green)); Sys.println(direct(2.5));
	}
}
