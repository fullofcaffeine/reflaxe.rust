/** `return`, `break` and `continue` in a `try` body leave the function or the loop, not only the body (haxe_rust-ufgk). **/
class Item {
	public var note:String = "";

	public function new(mode:Int) {
		try {
			if (mode == 1) {
				note = "early";
				return;
			}
			if (mode == 2)
				throw "bad";
			note = "end";
		} catch (e:String) {
			note = e;
		}
		note += " after";
	}
}

class SubItem extends Item {
	public function new(mode:Int) {
		super(mode);
		note += " sub";
	}
}

class Limited {
	public var kept:Int = 0;

	public function new(value:Int) {
		if (value > 3)
			return;
		if (value < 0)
			throw "negative";
		kept = value;
	}
}

class Careful extends Limited {
	public var note:String = "";

	public function new(value:Int) {
		try {
			super(value);
			note = "first";
		} catch (e:String) {
			super(3);
			note = e;
		}
	}

	public function self(wanted:Int):Careful {
		for (index in 0...3) {
			try {
				if (index == wanted)
					return this;
			} catch (e:String) {}
		}
		return new Careful(0);
	}
}

class Main {
	static function may(value:Int):Int {
		if (value == 7)
			throw "seven";
		return value;
	}

	/** `break` and `continue` as the value of a `switch` arm. **/
	static function arms(start:Int):String {
		var out = "";
		for (index in 0...4) {
			try {
				var word = switch (index + start) {
					case 0: "zero";
					case 1: continue;
					case 3: break;
					case _: "other" + may(index + start);
				};
				out += word;
			} catch (e:String) {
				out += e;
			}
		}
		return out;
	}

	static function endless(limit:Int):Int {
		try {
			var index = 0;
			while (true) {
				index++;
				if (index > limit)
					return index;
				may(index);
			}
		} catch (e:String) {}
		return -1;
	}

	static function bothReturn(mode:Int):Int {
		try {
			try {
				if (mode == 1)
					throw 1;
				return may(mode);
			} catch (e:Int) {
				return 2;
			}
		} catch (e:String) {}
		return -7;
	}

	static function plain(mode:Int):Void {
		try {
			if (mode == 1) {
				Sys.println("ret");
				return;
			}
			if (mode == 2)
				throw "bad";
			Sys.println("end");
		} catch (e:String) {
			Sys.println(e);
		}
		Sys.println("after");
	}

	static function number(mode:Int):Int {
		try {
			if (mode == 1)
				return 10;
			if (mode == 2)
				throw "bad";
		} catch (e:String) {
			return -1;
		}
		return 0;
	}

	static function always(mode:Int):Int {
		if (mode > 0) {
			try {
				return Std.parseInt("4" + mode);
			} catch (e:String) {
				return 2;
			}
		}
		return 3;
	}

	static function last(mode:Int):Int {
		try {
			if (mode == 2)
				throw "bad";
			return mode;
		} catch (e:String) {
			return -2;
		}
	}

	static function text(values:Array<String>, wanted:String):String {
		for (value in values) {
			try {
				if (value == wanted)
					return value;
				if (value == "")
					throw "empty";
			} catch (e:String) {
				Sys.println(e + " near " + wanted);
			}
		}
		return "none of " + wanted;
	}

	static function reused(name:String):String {
		for (index in 0...3) {
			try {
				if (index == 1)
					throw name;
				if (index == 2)
					return name;
			} catch (e:String) {
				Sys.println("caught " + e + name);
			}
		}
		return "";
	}

	static function loops(limit:Int):Int {
		var total = 0;
		for (index in 0...10) {
			try {
				if (index == 1)
					continue;
				if (index == 4)
					break;
				for (inner in 0...5) {
					if (inner == 1)
						continue;
					if (inner == 3)
						break;
					total += inner;
				}
				if (total > limit)
					return -total;
				if (index == 2)
					throw "two";
			} catch (e:String) {
				total += 100;
			}
			total += 10;
		}
		var count = 0;
		while (true) {
			count++;
			try {
				if (count > 3)
					break;
			} catch (e:String) {}
		}
		do {
			count++;
			try {
				if (count % 2 == 0)
					continue;
				if (count > 8)
					break;
			} catch (e:String) {}
			total++;
		} while (count < 20);
		return total * 100 + count;
	}

	/** `continue` in `do … while` still evaluates the condition. **/
	static function untilFive(skip:Int, stop:Int):String {
		var out = "";
		var index = 0;
		do {
			if (index == skip)
				continue;
			var inner = 0;
			do {
				if (inner == 1)
					continue;
				out += inner;
			} while (++inner < 3);
			try {
				if (index == stop)
					break;
				if (index == skip + 1)
					continue;
			} catch (e:String) {}
			out += "/" + index + " ";
		} while (++index < 5);
		return out + index;
	}

	static function nested(mode:Int):String {
		try {
			try {
				if (mode == 0)
					return "inner";
				if (mode == 1)
					throw 5;
				if (mode == 2)
					throw "outer";
			} catch (e:Int) {
				if (mode == 1)
					return "from catch";
			}
			if (mode == 3)
				return "middle";
		} catch (e:String) {
			Sys.println(e);
		}
		return "end";
	}

	static function valued(mode:Int):Int {
		var value = try {
			if (mode == 1)
				return 100;
			if (mode == 2)
				throw "bad";
			mode * 2;
		} catch (e:String) {
			7;
		};
		return value + 1;
	}

	static function maybe(mode:Int):Null<Item> {
		try {
			if (mode == 1)
				return null;
			if (mode == 2)
				return new Item(0);
		} catch (e:String) {}
		return new Item(1);
	}

	static function generic<T>(value:T, early:Bool):Array<T> {
		try {
			if (early)
				return [value];
		} catch (e:String) {}
		return [];
	}

	static function main():Void {
		for (mode in 0...4) {
			plain(mode);
			Sys.println([number(mode), always(mode), last(mode), valued(mode)].join(","));
			Sys.println(nested(mode));
			Sys.println(new Item(mode).note + "|" + new SubItem(mode).note);
			var found = maybe(mode);
			Sys.println(found == null ? "null" : found.note);
		}
		Sys.println(text(["a", "", "b"], "b") + " " + text(["a"], "z"));
		Sys.println(reused("name"));
		Sys.println(loops(1000) + " " + loops(5));
		Sys.println(untilFive(1, 4) + " " + untilFive(0, 9));
		Sys.println([for (start in [0, 2, 4, 5]) arms(start)].join(" "));
		Sys.println([endless(2), endless(9), bothReturn(1), bothReturn(7), bothReturn(8)].join(","));
		for (value in [2, 5, -1]) {
			var careful = new Careful(value);
			Sys.println(careful.kept + careful.note + (careful.self(1) == careful) + (careful.self(5) == careful));
		}
		var arrow = (value:Int) -> {
			try {
				return may(value) * 2;
			} catch (e:String) {
				return -2;
			}
		};
		Sys.println(arrow(3) + arrow(7));
		Sys.println(generic("x", true).length + generic(1, false).length);
		var early = function(flag:Bool):String {
			try {
				if (flag)
					return "yes";
			} catch (e:String) {}
			return "no";
		};
		Sys.println(early(true) + early(false));
	}
}
