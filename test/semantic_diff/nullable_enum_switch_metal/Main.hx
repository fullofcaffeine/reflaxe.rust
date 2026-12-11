/**
	Switches on an explicit `Null<Enum>` value in the metal profile (haxe_rust-8os3); the portable copy is
	`nullable_enum_switch`. A null subject matches `case null` when
	there is one; otherwise the switch, even with a default arm, throws Haxe's null-access error, as does
	reading a payload. Present values match their constructors as usual.
**/
enum Mode {
	Ready;
	Count(value:Int);
	Named(label:String, size:Int);
}

enum Box<T> {
	Full(v:T);
	Empty;
}

class Main {
	static function exhaustive(m:Null<Mode>):String {
		return switch (m) {
			case Ready: "ready";
			case Count(v): "count " + v;
			case Named(label, size): label + "/" + size;
		}
	}

	static function withDefault(m:Null<Mode>):String {
		return switch (m) {
			case Ready: "ready";
			case _: "other";
		}
	}

	static function withNullCase(m:Null<Mode>):String {
		return switch (m) {
			case null: "null case";
			case Ready: "ready";
			case Count(v): "count " + v;
			case Named(label, _): "named " + label;
		}
	}

	static function payload(m:Null<Mode>):String {
		return switch (m) {
			case Count(v) if (v > 1): "big " + v;
			case Count(v): "small " + v;
			default: "no count";
		}
	}

	static function boxed(b:Null<Box<Int>>):String {
		return switch (b) {
			case Full(v): "full " + v;
			case Empty: "empty";
			case null: "no box";
		}
	}

	static function statement(m:Null<Mode>):String {
		var out = "start";
		switch (m) {
			case Count(v):
				out += " count " + v;
			case Ready | Named(_, _):
				out += " other";
		}
		return out;
	}

	static function twice(m:Null<Mode>):String {
		return withNullCase(m) + " & " + withNullCase(m);
	}

	static function keepBox<T>(b:Null<Box<T>>):String {
		return b == null ? "no box" : "box";
	}

	static function forwardBox<T>(b:Null<Box<T>>):String {
		return keepBox(b);
	}

	static function attempt(label:String, run:() -> String):Void {
		try {
			Sys.println(label + ": " + run());
		} catch (e:haxe.Exception) {
			Sys.println(label + " threw");
		}
	}

	static function main():Void {
		var values:Array<Null<Mode>> = [Ready, Count(1), Count(5), Named("n", 2), null];
		for (value in values) {
			attempt("exhaustive", () -> exhaustive(value));
			attempt("default", () -> withDefault(value));
			attempt("null case", () -> withNullCase(value));
			attempt("payload", () -> payload(value));
			attempt("statement", () -> statement(value));
			attempt("twice", () -> twice(value));
		}
		attempt("box full", () -> boxed(Full(3)));
		attempt("box empty", () -> boxed(Empty));
		attempt("box null", () -> boxed(null));
		attempt("forward full", () -> forwardBox(Full("x")));
		var noBox:Null<Box<Int>> = null;
		attempt("forward null", () -> forwardBox(noBox));
	}
}
