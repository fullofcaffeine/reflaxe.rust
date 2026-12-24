// EnumValue and the Type functions about one enum value (haxe_rust-6mc8).
enum Color { Red; Rgb(r:Int, name:String); Wrap(c:Color); }
enum Plain { A; B; }
class Main {
	static function describe(v:EnumValue):String return v.getName() + v.getIndex() + v.getParameters().length;
	static function main() {
		var v:EnumValue = Rgb(3, "x"); Sys.println(describe(v)); Sys.println(describe(Red)); Sys.println(describe(A));
		var c = Wrap(Red); Sys.println(c.getName() + c.getIndex() + c.getParameters()); Sys.println(c.match(Wrap(_)));
		Sys.println(Type.enumConstructor(c) + Type.enumIndex(Rgb(1, "a"))); Sys.println(Type.enumParameters(Rgb(1, "a")));
		Sys.println(Type.enumEq(Rgb(1, "a"), Rgb(1, "a")) + " " + Type.enumEq(Red, c)); Sys.println(c.equals(Wrap(Red)));
		Sys.println(v); var list:Array<EnumValue> = [Red, B]; for (e in list) Sys.println(e.getName()); Sys.println(v == v);
		var p:Array<Dynamic> = v.getParameters(); Sys.println(p[0] + 1); // dynamic-usage-guard: allow getParameters returns untyped values
	}
}
