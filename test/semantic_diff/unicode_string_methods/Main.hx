enum abstract Shade(Int) { var Dark = 1; var Light = 2; }
class Main {
	static function pick(?s:Shade):String return s == null ? "none" : s == Dark ? "dark" : "light";
	static function def(s:Shade = Light, n:Int = 3):String return (s == Light ? "light" : "dark") + n;
	static function main() {
		Sys.println(pick()); Sys.println(pick(Dark)); Sys.println(def()); Sys.println(def(Dark)); Sys.println(def(Dark, 1));
		Sys.println(Std.string(null)); trace(null);
		Sys.println(Std.isOfType(1, Float)); Sys.println(Std.isOfType(1.5, Int)); Sys.println(Std.isOfType(2.0, Int)); Sys.println(Std.isOfType("a", String));
		var u:UnicodeString = "héllo wörld"; Sys.println(u.indexOf("w")); Sys.println(u.charAt(1)); Sys.println(u.length); Sys.println(u.lastIndexOf("l")); Sys.println(u.substr(1, 3));
	}
}
