enum Shape {
	Named(name:String);
	Empty;
}

class Box {
	public var text:String;

	public function new(text:String)
		this.text = text;
}

/** Locals that a try body gives or uses, and that are read again later (haxe_rust-yyvm, haxe_rust-egea). **/
class Main {
	static function fail(text:String):String {
		if (text == "bad")
			throw "failed " + text;
		return text;
	}

	static function useBox(box:Box):String {
		if (box.text == "bad")
			throw "box";
		return box.text;
	}

	static function useShape(shape:Shape):String
		return switch (shape) {
			case Named("bad"): throw "shape";
			case Named(name): name;
			case Empty: "empty";
		};

	static function value(text:String):String {
		var kept = try text catch (e:haxe.Exception) "x";
		return kept + text;
	}

	static function inBoth(text:String):String {
		var box = new Box(text);
		var shape = Named(text);
		var out = "";
		try {
			out += fail(text);
		} catch (e:Dynamic) { // dynamic-usage-guard: allow the test catches every thrown value
			out += text + "?";
		}
		try {
			out += useBox(box);
		} catch (e:String) {
			out += box.text + e;
		}
		try {
			out += useShape(shape);
		} catch (e:String) {
			out += e + switch (shape) {
				case Named(name): name;
				case Empty: "";
			};
		}
		return out;
	}

	static function chosen(first:Bool, a:String, b:String):String {
		var picked = try {
			if (first) a else fail(b);
		} catch (e:String) a;
		return picked + a + b;
	}

	static function inSwitch(k:Int, text:String):String {
		var got = switch (k) {
			case 0: try text catch (e:haxe.Exception) "x";
			case 1: text;
			default: "d";
		};
		return got + text;
	}

	static function repeated(text:String):String {
		var out = "";
		for (i in 0...3) {
			var part = try text catch (e:haxe.Exception) "x";
			out += part + i;
		}
		return out;
	}

	static function caught(text:String):String {
		var got = try fail("bad") catch (e:String) text;
		return got + text;
	}

	static function returned(text:String):String {
		try {
			if (text.length > 1)
				return text;
		} catch (e:haxe.Exception) {
			return "caught " + text;
		}
		return "short " + text;
	}

	static function arrays(items:Array<Int>):Int {
		var same = try items catch (e:haxe.Exception) [];
		same.push(1);
		return items.length;
	}

	static function boxes(box:Box):String {
		var same = try box catch (e:haxe.Exception) null;
		same.text += "!";
		return box.text;
	}

	static function blocks(text:String, items:Array<Int>):String {
		var seen = 0;
		var kept = try {
			seen++;
			text;
		} catch (e:haxe.Exception) {
			seen--;
			text;
		}
		var plain = {
			seen++;
			text;
		};
		var shared = {
			seen++;
			items;
		};
		shared.push(seen);
		var show = () -> {
			seen++;
			text;
		};
		return kept + plain + show() + show() + text + items.length + seen;
	}

	static function last(text:String):String
		return try text catch (e:haxe.Exception) "x";

	static function fromClosures(text:String, items:Array<Int>):Void {
		var give = () -> {
			var size = items.length;
			if (size > 1) text else "short";
		};
		var early = function(first:Bool):Array<Int> {
			if (first)
				return items;
			try {
				return items;
			} catch (e:haxe.Exception) {
				return items;
			}
		};
		Sys.println(give() + give());
		Sys.println(early(true).length + early(false).length + early(true).length);
	}

	static function lastRead(text:String, stops:Array<Int>, fail:Bool):String {
		for (stop in stops) {
			if (stop == 2)
				return text;
		}
		return try {
			if (fail)
				throw "failed";
			text;
		} catch (e:String) {
			text + e;
		}
	}

	static function main():Void {
		fromClosures("again", [1, 2]);
		Sys.println(lastRead("last", [1, 2], false));
		Sys.println(lastRead("last", [1], false));
		Sys.println(lastRead("last", [], true));
		Sys.println(value("v"));
		Sys.println(inBoth("good"));
		Sys.println(inBoth("bad"));
		Sys.println(chosen(true, "a", "b"));
		Sys.println(chosen(false, "a", "b"));
		Sys.println(chosen(false, "a", "bad"));
		for (k in 0...3)
			Sys.println(inSwitch(k, "s"));
		Sys.println(repeated("r"));
		Sys.println(caught("c"));
		Sys.println(returned("long") + returned("s"));
		Sys.println(arrays([1, 2]));
		Sys.println(boxes(new Box("b")));
		Sys.println(blocks("t", [1]));
		Sys.println(last("l"));
	}
}
