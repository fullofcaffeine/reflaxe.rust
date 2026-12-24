// Std.downcast gives the same object as a child class or interface, or null (haxe_rust-c7oi).
interface Named { function name():String; }
class Base { public var n = 1; public function new() {} }
class Sub extends Base implements Named { public var s = "s"; public function name() return "sub"; }
class Other extends Base {}
class Main {
	static function find(b:Base):Sub return Std.downcast(b, Sub);
	static function main() {
		var b:Base = new Sub();
		var o:Base = new Other();
		var none:Base = null;
		var s = Std.downcast(b, Sub);
		Sys.println(s != null ? s.s : "null");
		Sys.println((find(o) == null) + " " + (Std.downcast(none, Sub) == null) + " " + (find(b) == s));
		s.n = 5;
		Sys.println(b.n);
		var named:Named = s;
		var back = Std.downcast(named, Sub);
		Sys.println(back.n + named.name());
		for (item in [b, o]) switch (Std.downcast(item, Other)) { case null: Sys.println("no"); case found: Sys.println("other " + found.n); }
	}
}
