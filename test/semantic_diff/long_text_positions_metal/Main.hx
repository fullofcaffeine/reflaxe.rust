/** Reading a long text by position (haxe_rust-u4lg). **/
class Main {
	/** Counts the words the way a hand-written parser does. **/
	static function words(text:String):Int {
		var count = 0;
		var at = 0;
		while (at < text.length) {
			while (at < text.length && text.charCodeAt(at) == " ".code)
				at++;
			if (at >= text.length)
				break;
			count++;
			while (at < text.length && text.charCodeAt(at) != " ".code)
				at++;
		}
		return count;
	}

	static function check(name:String, unit:String):Void {
		var long = new StringBuf();
		for (_ in 0...60)
			long.add(unit);
		for (text in [unit, long.toString()]) {
			var length = text.length;
			Sys.println(name + " " + length + " " + words(text));
			var sum = 0;
			for (at in 0...length)
				sum += StringTools.fastCodeAt(text, at) & 0xfff;
			Sys.println(sum);
			for (at in [-1, 0, 1, 2, 5, 62, 63, 64, 65, 127, 128, 129, length - 1, length, length + 1]) {
				var code = text.charCodeAt(at);
				var parts = [text.charAt(at), code == null ? "none" : "" + code, text.substring(at, at + 3)];
				if (at >= 0)
					parts.push(text.substr(at, 2));
				Sys.println(at + ": " + parts.join("|"));
			}
			Sys.println(text.substr(-4) + "|" + text.substr(-4, 2) + "|" + text.substr(3, 0) + "|" + text.substring(9, 4));
			var last = text.charAt(length - 2);
			for (start in [0, 3, 64, length - 3, length])
				Sys.println(text.indexOf(last, start) + " " + text.lastIndexOf(last, start));
			Sys.println(text.indexOf("zz") + " " + text.lastIndexOf("zz") + " " + text.indexOf(unit, 1) + " " + text.lastIndexOf(unit));
		}
	}

	static var asked:Array<Int> = [];

	static function at(index:Int):Int {
		asked.push(index);
		return index;
	}

	/** Reading null text throws before the arguments run. **/
	static function checkNull(text:Null<String>) {
		var calls = [() -> text.charAt(at(1)), () -> text.substr(at(2), at(3)), () -> "" + text.indexOf("a", at(4))];
		for (call in calls)
			Sys.println(try call() catch (error:haxe.Exception) "null");
		Sys.println(asked.join(","));
	}

	static function main() {
		checkNull(null);
		checkNull("banana");
		check("plain", "one two, 3 ");
		check("accents", "café déjà vu ");
		check("mixed", "a→b 😀 ünd ");
		// Short, because metal uses a Rust `String`, which walks from its start to a position.
		var big = StringTools.rpad("", "word ", 4000);
		Sys.println(words(big));
		Sys.println(words("é" + big));
	}
}
