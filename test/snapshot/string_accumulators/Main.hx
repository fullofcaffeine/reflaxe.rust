/**
	Text built by appending grows one Rust `String` (haxe_rust-ynlj).

	- `join` and `csv`: nothing reads the text while it grows, so the appends are `push_str` calls on a
	  local Rust `String`, converted to a Haxe String once where the text is first read (portable) or used
	  as is (metal, whose Strings are Rust Strings).
	- `progress`, `shared`, and `filled`: the text is read between appends, captured by a closure, or
	  the StringBuf is passed to a function, so they keep the general lowering. In metal, `progress` still
	  appends in place, because a Rust `String` local can grow wherever it is.
**/
class Main {
	static function join(words:Array<String>):String {
		var text = "";
		for (word in words) {
			text += word;
			text += ";";
		}
		return text;
	}

	static function csv(values:Array<Int>):String {
		var buf = new StringBuf();
		for (value in values) {
			buf.add(value);
			buf.addChar(44);
		}
		return buf.toString() + "/" + buf.length;
	}

	static function progress(count:Int):String {
		var text = "";
		var lengths = 0;
		for (i in 0...count) {
			text += "ab";
			lengths += text.length;
		}
		return text + "/" + lengths;
	}

	static function shared(count:Int):String {
		var text = "";
		var append = (part:String) -> text += part;
		for (i in 0...count)
			append("x");
		return text;
	}

	static function fill(buf:StringBuf, count:Int):Void {
		for (i in 0...count)
			buf.add(i);
	}

	static function filled(count:Int):String {
		var buf = new StringBuf();
		fill(buf, count);
		return buf.toString();
	}

	static function main() {
		var count = Std.parseInt("3");
		Sys.println(join(["a", "b", "c"]));
		Sys.println(csv([1, 2, 3]));
		Sys.println(progress(count));
		Sys.println(shared(count));
		Sys.println(filled(count));
	}
}
