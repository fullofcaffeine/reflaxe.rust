import haxe.io.Bytes;
class Main {
	static function main() {
		var b:Dynamic = "ab"; // dynamic-usage-guard: allow the test holds text in an untyped value
		Sys.println(Bytes.ofString(b).length);
		Sys.println(Bytes.ofString(b).length);
		var h:Dynamic = "0a"; Sys.println(Bytes.ofHex(h).length + Bytes.ofHex(h).length); // dynamic-usage-guard: allow the test holds text in an untyped value
		var p:Dynamic = "a/b"; Sys.println(haxe.io.Path.directory(p) + haxe.io.Path.directory(p)); // dynamic-usage-guard: allow the test holds text in an untyped value
	}
}
