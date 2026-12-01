/**
	Writing an optional anonymous-object field stores it as its declared nullable value, so reading it
	back works (haxe_rust-4mxz); it used to be stored bare and the next read panicked. Concatenating a
	nullable Bool, Int, or Float prints the value or `null`; it used to fail to compile.
**/
typedef Opt = {?opt:Int, ?f:Float, ?b:Bool, ?s:String};

class Main {
	static function main() {
		var o:Opt = {};
		Sys.println(o.opt == null);
		o.opt = 5;
		Sys.println(o.opt);
		o.opt = o.opt + 10;
		Sys.println(o.opt);
		o.f = 1.5;
		o.b = true;
		o.s = "x";
		Sys.println(o.f + " " + o.b + " " + o.s);
		o.f = 2;
		Sys.println("f=" + o.f);
		o.opt = null;
		o.b = null;
		Sys.println((o.opt == null) + " " + (o.b == null) + " " + o.opt + " " + o.b);

		var literal:Opt = {opt: 1, b: false};
		literal.opt = literal.opt * 7;
		Sys.println(literal.opt + " " + literal.b + " " + literal.f);

		var nb:Null<Bool> = null;
		var ni:Null<Int> = 3;
		var nf:Null<Float> = null;
		Sys.println("locals " + nb + " " + ni + " " + nf);
	}
}
