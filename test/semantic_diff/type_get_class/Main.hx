// Type.getClass of objects, null and untyped values (haxe_rust-c7oi).
class Fault extends haxe.Exception { override public function toString():String return Type.getClassName(Type.getClass(this)) + ": " + message; }
interface Named { function name():String; }
class Base implements Named { public function new() {} public function name() return Type.getClassName(Type.getClass(this)); }
class Sub extends Base {}
class Plain { public var x = 1; public function new() {} }
enum Color { Red; }
class Main {
	static function main() {
		Sys.println(Type.getClassName(Type.getClass(new Fault("a"))));
		Sys.println(new Fault("b").toString());
		var b:Base = new Sub(); var n:Named = b; var p = new Plain(); var none:Plain = null; var noBase:Base = null;
		Sys.println(b.name() + " " + n.name() + " " + new Base().name());
		Sys.println(Type.getClassName(Type.getClass(b)) + " " + Type.getClassName(Type.getClass(n)));
		Sys.println((Type.getClass(p) == Plain) + " " + (Type.getClass(none) == null) + " " + (Type.getClass(noBase) == null) + " " + (Type.getClass(b) == Base));
		var d:Dynamic = b; // dynamic-usage-guard: allow the test reads an untyped value
		Sys.println(Type.getClassName(Type.getClass(d)));
		d = Red; Sys.println(Type.getClass(d) == null);
		d = 3; Sys.println(Type.getClass(d) == null);
		d = null; Sys.println(Type.getClass(d) == null);
		d = "s"; Sys.println(Type.getClass(d) == String);
		p.x++;
		Sys.println(p.x);
	}
}
