import haxe.ds.Either;
class Main {
	static function parse(s:String):Either<String, Int> { var n = Std.parseInt(s); return n == null ? Left("bad " + s) : Right(n); }
	static function main() {
		for (s in ["1", "x"]) {
			var r = parse(s);
			Sys.println(r);
			Sys.println(switch r { case Left(e): e; case Right(n): "n" + (n + 1); });
		}
	}
}
