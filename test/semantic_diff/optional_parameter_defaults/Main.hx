class Main {
	static function optFloat(?x:Float = 4.5):Float return x;
	static function optInt(?x:Int = 6):Int return x + 1;
	static function optBool(?x:Bool = true):Bool return x;
	static function nullInt(x:Null<Int> = 9):Null<Int> return x;
	static function changed(?x:Int = 2):Int { x = x + 1; return x; }
	static function text(?s:String = "t"):String return s;
	static function noText():Null<String> return null;
	static function noFloat():Null<Float> return null;
	static function attempt(name:String, f:Void->String) { try Sys.println(name + " " + f()) catch (e:haxe.Exception) Sys.println(name + " threw"); }
	static function main() {
		var nf = noFloat(); var ni:Null<Int> = null; var nb:Null<Bool> = null;
		attempt("omitted", () -> "" + optFloat());
		attempt("literal", () -> "" + optFloat(null));
		attempt("variable", () -> "" + optFloat(nf));
		attempt("value", () -> "" + optFloat(0.75));
		attempt("int", () -> optInt() + " " + optInt(null) + " " + optInt(ni) + " " + optInt(8));
		attempt("bool", () -> optBool() + " " + optBool(null) + " " + optBool(nb) + " " + optBool(false));
		attempt("changed", () -> changed() + " " + changed(ni) + " " + changed(5));
		attempt("text", () -> text() + " " + text(null) + " " + text(noText()) + " " + text("u"));
		var f = optFloat; attempt("function", () -> f() + " " + f(nf) + " " + f(1.5));
		var local = function(?y:Int = 3) return y; attempt("local", () -> local() + " " + local(ni) + " " + local(4));
		attempt("nullInt", () -> nullInt() + " " + nullInt(null) + " " + nullInt(ni) + " " + nullInt(3));
	}
}
