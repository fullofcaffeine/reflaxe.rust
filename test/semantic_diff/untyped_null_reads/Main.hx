class Main {
	static function attempt(name:String, f:Void->Void) { try { f(); Sys.println(name + " ok"); } catch (e:haxe.Exception) Sys.println(name + " " + (e.message != "")); }
	static function main() {
		var n:Dynamic = null; var o:Dynamic = {a: null}; var l:Dynamic = ([null, 1]:Array<Dynamic>); // dynamic-usage-guard: allow the program checks untyped values
		attempt("read", () -> { var x = n.a; Sys.println(x); });
		attempt("print", () -> Sys.println(n.a));
		attempt("nested", () -> Sys.println(o.a.b));
		attempt("missing", () -> Sys.println(o.z));
		attempt("missing nested", () -> Sys.println(o.z.b));
		attempt("element", () -> Sys.println(l[0].b));
		attempt("outside", () -> Sys.println(l[7].b));
		attempt("number", () -> Sys.println(l[1].b));
		attempt("write", () -> n.a = 1);
		attempt("reflect", () -> Sys.println(Reflect.field(n, "a")));
		attempt("length", () -> Sys.println(n.length));
	}
}
