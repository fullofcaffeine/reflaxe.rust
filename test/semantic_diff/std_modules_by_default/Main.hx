// Standard library modules that the program uses are part of the crate, without a define (haxe_rust-p906.1).
import haxe.ds.Either;
class Main {
	static function sum(...numbers:Int):Int {
		var total = 0;
		for (n in numbers)
			total += n;
		return total;
	}
	static function show(e:Either<Int, String>):String
		return switch e {
			case Left(n): "left " + n;
			case Right(s): "right " + s;
		}
	static function main() {
		Sys.println(show(Left(1)) + ", " + show(Right("b")));
		Sys.println(sum(1, 2, 3) + " " + sum());
		try {
			throw new haxe.ValueException(5);
		} catch (e:haxe.ValueException) {
			Sys.println(e.message + " " + e.value);
		}
		var xml = Xml.parse("<a k='1'><b/>text</a>");
		var access = new haxe.xml.Access(xml.firstElement());
		Sys.println(access.att.k + " " + access.hasNode.b + " " + access.hasNode.c);
		Sys.println(xml.toString());
		Sys.println(haxe.io.Path.join(["a", "../b", "c.txt"]) + " " + new haxe.io.Path("x/y.z").ext);
	}
}
