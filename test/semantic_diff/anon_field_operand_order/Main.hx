/**
	Reading an anonymous-object field evaluates to its value before a later operand runs
	(haxe_rust-dxyc). The read used to keep the object's lock until the end of the statement, so a later
	call that wrote the object hung.
**/
typedef Rec = {a:String, n:Int};
typedef Outer = {b:{c:Int}};

class Main {
	static function setN(o:Rec):Int {
		o.n = o.n + 10;
		return 1;
	}

	static function setA(o:Rec):String {
		o.a = o.a + "!";
		return "s";
	}

	static function add(x:Int, y:Int):Int {
		return x * 100 + y;
	}

	static function two(x:String, y:String):String {
		return x + "/" + y;
	}

	static function setC(o:Outer):Int {
		o.b.c = o.b.c + 5;
		return 1;
	}

	static function make():Rec {
		return {a: "m", n: 7};
	}

	static function main() {
		var o:Rec = {a: "x", n: 2};
		Sys.println(o.n + setN(o));
		Sys.println(add(o.n, setN(o)));
		Sys.println(o.n < setN(o));
		Sys.println(o.a == setA(o));
		Sys.println(two(o.a, setA(o)));
		Sys.println([o.a, setA(o), o.a].join(","));
		Sys.println(o.a.length + setN(o));
		Sys.println(o.a + " " + o.n);

		// A nested field, a guard in a switch, and a read from a call result inside raw Rust.
		var outer:Outer = {b: {c: 1}};
		Sys.println(outer.b.c + setC(outer));
		switch (o.n) {
			case x if (x > setN(o)):
				Sys.println("guard " + x + " " + o.n);
			case _:
				Sys.println("other");
		}
		#if rust_output
		var raw:Int = untyped __rust__("{0} + 1", make().n);
		#else
		var raw:Int = make().n + 1;
		#end
		Sys.println(raw);
	}
}
