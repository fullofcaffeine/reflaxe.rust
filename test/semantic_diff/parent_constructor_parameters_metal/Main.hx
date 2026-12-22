/** A parent constructor may change its own parameters and reuse their names without touching the child's (haxe_rust-srfr). **/
class Par {
	public var count:Int = 0;
	public var label:String = "";
	public var list:Array<Int>;

	public function new(n:Int, s:String, items:Array<Int>, ?extra:Int) {
		n += 1;
		count = n;
		s += "!";
		label = s + s.length;
		if (extra == null)
			extra = 40;
		var added:Int = extra;
		count += added;
		while (n > 0)
			n--;
		items = items.concat([n, extra]);
		list = items;
	}
}

/** Changes its parameters, and leaves early from the body or from inside a `try`. **/
class Leaves {
	public var count:Int = 0;
	public var label:String = "none";

	public function new(n:Int, s:String) {
		n += 1;
		s += "!";
		if (n > 10)
			return;
		label = s;
		try {
			if (n == 5)
				return;
			if (n == 6)
				throw "six";
			n *= 2;
			s += "t";
		} catch (e:String) {
			s = e;
			n = -n;
		}
		count = n;
		label += s;
	}
}

class LeavesChild extends Leaves {
	public var after:String;

	public function new(n:Int, s:String) {
		super(n, s);
		after = n + s;
	}
}

class LeavesTried extends Leaves {
	public var after:String = "";

	public function new(n:Int, s:String) {
		try {
			super(n, s);
		} catch (e:String) {
			after = e;
		}
		n--;
		after += n + s;
	}
}

class SameName extends Par {
	public var after:String;

	public function new(n:Int, s:String) {
		super(n, s, [n]);
		after = n + s;
	}
}

class OtherName extends Par {
	public var after:String;

	public function new(first:Int, second:String) {
		var kept = [first];
		super(first, second, kept, 2);
		after = first + second + kept.length;
	}
}

class Late extends Par {
	public var after:String;

	public function new(n:Int, s:String) {
		var items = [n, n];
		n *= 2;
		if (n > 10)
			super(n, s, items);
		else
			super(n + 1, s + "?", items, n);
		n++;
		s += ".";
		after = n + s + items.length;
	}
}

class Grand extends Late {
	public var own:String;

	public function new(s:String, n:Int) {
		s = s + "g";
		super(n, s);
		own = s + n;
	}
}

class Captured {
	public var text:String = "";
	public var bump:Void->Int;

	public function new(n:Int, value:Int) {
		var add = function(value:Int):Int return value * 100;
		bump = function():Int {
			n += 10;
			return n;
		};
		text = add(3) + ":" + value + ":";
		{
			var value = value + 5;
			text += value;
		}
		n++;
	}
}

class CapturedChild extends Captured {
	public var own:Int;

	public function new(n:Int) {
		super(n, 7);
		own = n;
	}
}

class Generic<T> {
	public var held:T;

	public function new(value:T, other:T, swap:Bool) {
		held = value;
		if (swap) {
			value = other;
			held = value;
		}
	}
}

class GenericChild extends Generic<String> {
	public function new(value:String) {
		super(value, "other", value == "x");
		held += value;
	}
}

class Main {
	static function show(value:Par):String {
		return value.count + " " + value.label + " " + value.list.join(",");
	}

	static function main():Void {
		Sys.println(show(new Par(1, "p", [9])));
		for (n in [1, 4, 5, 12]) {
			var leaves = new LeavesChild(n, "l");
			var tried = new LeavesTried(n, "t");
			Sys.println([leaves.count + leaves.label + leaves.after, tried.count + tried.label + tried.after].join(" "));
		}
		var same = new SameName(2, "same");
		Sys.println(show(same) + " " + same.after);
		var other = new OtherName(3, "other");
		Sys.println(show(other) + " " + other.after);
		for (n in [4, 8]) {
			var late = new Late(n, "late");
			Sys.println(show(late) + " " + late.after);
		}
		var grand = new Grand("s", 5);
		Sys.println(show(grand) + " " + grand.after + " " + grand.own);
		var captured = new CapturedChild(1);
		Sys.println(captured.text + " " + captured.own + " " + captured.bump() + " " + captured.bump());
		Sys.println(new GenericChild("x").held + " " + new GenericChild("y").held);
	}
}
