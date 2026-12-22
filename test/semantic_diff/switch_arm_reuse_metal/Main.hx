enum Shape {
	Named(name:String);
	Pair(left:String, right:String);
	Empty;
}

/** Switch arms that give a local which is read again later (haxe_rust-s9gc). **/
class Main {
	static function pick(k:Int):String {
		var present = "p" + k;
		var other = "o";
		var joined = (switch (k) {
			case 1: present;
			case 2: "lit";
			default: other;
		}) + "!";
		var plain = switch (k) {
			case 1: present;
			case 2: joined;
			default: other;
		};
		return joined + plain + present + other;
	}

	static function shape(value:Shape, fallback:String):String {
		var text = switch (value) {
			case Named(name): name;
			case Pair(left, right) if (left == "a"): right;
			case Pair(left, _): left;
			case Empty: fallback;
		};
		return text + "/" + fallback;
	}

	static function looped(words:Array<String>):String {
		var last = "start";
		var out = "";
		for (i in 0...words.length) {
			last = switch (i % 3) {
				case 0: last;
				case 1: words[i];
				default: out;
			};
			out += last + ";";
		}
		return out;
	}

	static function arrays(k:Int):Int {
		var first = [1, 2];
		var second = [3];
		var chosen = switch (k) {
			case 0: first;
			case 1: second;
			default: [];
		};
		chosen.push(9);
		return first.length * 100 + second.length * 10 + chosen.length;
	}

	static function last(k:Int, text:String):String
		return switch (k) {
			case 0: text;
			case 1: text;
			default: "none";
		};

	static function shared(k:Int):String {
		var text = "s" + k;
		var show = () -> switch (k) {
			case 0: text;
			case 1: "one";
			default: text;
		};
		return show() + show() + text;
	}

	static function self(text:String):String {
		var same = switch (text) {
			case "x": "ex";
			case other: other;
		};
		return same + text;
	}

	static function main():Void {
		for (k in 0...4) {
			Sys.println(pick(k));
			Sys.println(arrays(k));
			Sys.println(last(k, "t"));
			Sys.println(shared(k));
		}
		for (value in [Named("n"), Pair("a", "b"), Pair("c", "d"), Empty])
			Sys.println(shape(value, "f"));
		Sys.println(looped(["a", "b", "c", "d", "e"]));
		Sys.println(self("x") + self("y"));
	}
}
