// Std.downcast of untyped values, Type.getEnum, and text that XML and HTML escape (haxe_rust-p906).
interface Named { function name():String; }
class Base { public var n = 1; public function new() {} }
class Sub extends Base implements Named { public function name() return "sub"; }
enum Color { Red; Rgb(r:Int); }
class Main {
	static function main() {
		var held:Dynamic = new Sub(); // dynamic-usage-guard: allow the test holds untyped values
		Sys.println((Std.downcast(held, Base) != null) + " " + (Std.downcast(held, Sub) != null) + " " + Std.downcast(held, Named).name());
		var text:Dynamic = "text"; var none:Dynamic = null; var base:Dynamic = new Base(); // dynamic-usage-guard: allow the test holds untyped values
		Sys.println((Std.downcast(text, Base) == null) + " " + (Std.downcast(none, Base) == null) + " " + (Std.downcast(base, Sub) == null) + " " + (Std.downcast(base, Named) == null));
		var c = Red; var no:Null<Color> = null;
		Sys.println(Type.getEnumName(Type.getEnum(c)) + " " + Type.getEnumName(Type.getEnum(Rgb(2))) + " " + (Type.getEnum(c) == Color) + " " + (Type.getEnum(no) == null));
		Sys.println(StringTools.htmlEscape("it's \"a\" <b>") + " " + StringTools.htmlEscape("it's \"a\"", true) + " " + StringTools.htmlEscape("'", false));
		Sys.println(Xml.parse("<a t=\"it's\">it's \"b\"</a>").toString());
		var b = haxe.io.Bytes.ofString("abc");
		Sys.println(b.getData().length); 
	}
}
