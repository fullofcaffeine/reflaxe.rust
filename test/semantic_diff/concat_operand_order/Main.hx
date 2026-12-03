/**
	String concatenation evaluates each operand to a value, left to right, before the next operand runs
	(haxe_rust-f4vm). A field read followed by a call that writes the same field used to keep the field's
	lock held during the call, so the program hung.
**/
class Acc {
	public static var total:String = "t";

	public var acc:String = "a";
	public var other:String = "o";

	public function new() {}

	public function app():String {
		acc += "b";
		other += "p";
		total += "u";
		return "!";
	}
}

class Main {
	static function main() {
		var s = new Acc();
		Sys.println("" + s.acc + s.app() + " " + s.acc);
		Sys.println(s.app() + s.acc);
		Sys.println('${s.acc}-${s.other}-${s.app()}-${s.acc}');
		var text = "start:";
		text += s.acc + s.app();
		Sys.println(text);
		Sys.println(Acc.total + s.app() + Acc.total);
		var plain = "x" + s.acc + "y" + s.other;
		Sys.println(plain);

		// A local that a closure writes is read before the closure runs.
		var shared = "c";
		var bump = function():String {
			shared = shared + "d";
			return "?";
		};
		Sys.println(shared + bump() + shared);
		Sys.println('$shared${bump()}$shared');
	}
}
