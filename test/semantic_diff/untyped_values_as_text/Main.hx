import haxe.io.Bytes;

/** Untyped values that Haxe itself reads as text. An unchecked read gives the text of a number. **/
class Main {
	static function apply(read:Dynamic->String, value:Dynamic):String // dynamic-usage-guard: allow the case needs an untyped value
		return read(value);

	static function name(text:String):String
		return "<" + text + ">";

	/** The text of both arguments is untyped, and the encoding is named after it. **/
	static function bytes(text:Dynamic):Bytes // dynamic-usage-guard: allow the case needs an untyped value
		return Bytes.ofString(text, UTF8);

	static function main() {
		var items:Array<Dynamic> = [1, 2.5, true, "x", null]; // dynamic-usage-guard: allow the case needs an untyped value
		// Haxe types `item` as a String here.
		Sys.println(items.map(item -> "" + item).join(","));
		Sys.println(apply(item -> "" + item, 3));
		var number:Dynamic = 7; // dynamic-usage-guard: allow the case needs an untyped value
		var text:String = number;
		Sys.println(text + "!");
		Sys.println(name(number));
		try {
			Sys.println("cast " + cast(number, String));
		} catch (error:Dynamic) { // dynamic-usage-guard: allow the case needs an untyped value
			Sys.println("a checked cast refuses a number");
		}
		var word:Dynamic = "héllo"; // dynamic-usage-guard: allow the case needs an untyped value
		Sys.println(bytes(word).length + " " + Bytes.ofString(word).toHex());
		var digits:Dynamic = "00ff"; // dynamic-usage-guard: allow the case needs an untyped value
		Sys.println(Bytes.ofHex(digits).length);
		var path:Dynamic = "a/b.txt"; // dynamic-usage-guard: allow the case needs an untyped value
		Sys.println(haxe.io.Path.directory(path));
	}
}
