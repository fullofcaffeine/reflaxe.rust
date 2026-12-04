/**
	Text built by appending (haxe_rust-ynlj).

	The compiler grows a String local (`s += x`) or a local StringBuf in one Rust `String` when nothing
	can read the text while it grows, and converts it to a Haxe String once. Every case here must print
	what Haxe prints: the optimized loops, and the shapes that must keep the general lowering (a read
	between appends, a closure, an argument, a field, a value-position append).
	Enum values are left out: portable `Std.string` of an enum value does not match Haxe yet, with or
	without this optimization.
**/
class Point {
	public var x:Int;
	public var y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}

	public function toString():String {
		return "(" + x + "," + y + ")";
	}
}

class Holder {
	public var buf:StringBuf;

	public function new() {
		buf = new StringBuf();
	}
}

class Main {
	static var calls = 0;

	static function piece(i:Int):String {
		calls++;
		return "p" + i;
	}

	static function measure(text:String):Int {
		return text.length;
	}

	static function fill(b:StringBuf, n:Int):Void {
		for (i in 0...n)
			b.add(i);
	}

	static function operands():String {
		var s = "";
		var missing:String = null;
		var maybe:Null<Int> = null;
		var point = new Point(1, 2);
		var nothing:Point = null;
		var dyn:Dynamic = {a: 1}; // dynamic-usage-guard: allow fixture appends a Dynamic field read, formatted as Std.string does
		for (i in 0...2) {
			s += "s";
			s += i;
			s += 1.5;
			s += 2.0;
			s += i == 0;
			s += missing;
			s += maybe;
			s += point;
			s += nothing;
			s += [i, i + 1];
			s += dyn.a;
			s += ";";
		}
		return s;
	}

	static function startsWithText(n:Int):String {
		var s = "[";
		for (i in 0...n) {
			if (i > 0)
				s += ",";
			s += piece(i);
		}
		s += "]";
		return s;
	}

	static function nullStart():String {
		var s:String = null;
		for (i in 0...2)
			s += "n" + i;
		return s;
	}

	static function readInsideLoop():String {
		var s = "";
		var lengths = "";
		for (i in 0...4) {
			s += "ab";
			lengths += s.length + " ";
		}
		return s + "|" + lengths;
	}

	static function readInCondition():String {
		var s = "";
		while (s.length < 7)
			s += "xy";
		return s;
	}

	static function closureCaptures():String {
		var s = "";
		var add = (x:String) -> s += x;
		for (i in 0...3) {
			s += "<";
			add("c" + i);
		}
		var read = "";
		var t = "";
		for (i in 0...2)
			t += i;
		var show = () -> t + "!";
		read = show();
		return s + "|" + read;
	}

	static function passedBetweenAppends():String {
		var s = "";
		var total = 0;
		for (i in 0...3) {
			s += "abc";
			total += measure(s);
		}
		return s + "|" + total;
	}

	static function nestedLoops():String {
		var s = "";
		for (i in 0...3) {
			for (j in 0...i) {
				s += i * 10 + j;
				s += " ";
			}
			s += "/";
		}
		var rows = "";
		for (i in 0...2) {
			var row = "";
			for (j in 0...3)
				row += j;
			rows += row + ";";
		}
		return s + "|" + rows;
	}

	static function switchAndEarlyExit(limit:Int):String {
		var s = "";
		for (i in 0...10) {
			switch (i % 3) {
				case 0:
					s += "zero";
				case 1:
					s += "one";
				case _:
					s += i;
			}
			if (i == limit)
				break;
		}
		return s;
	}

	static function appendsAfterRead():String {
		var s = "a";
		for (i in 0...3)
			s += i;
		var snapshot = s;
		s += "-more";
		s += snapshot.length;
		return snapshot + "|" + s;
	}

	static function selfReference():String {
		var s = "x";
		for (i in 0...3)
			s += s.length;
		var t = "ab";
		t += t;
		return s + "|" + t;
	}

	static function valuePosition():String {
		var s = "";
		var last = "";
		for (i in 0...3)
			last = (s += i);
		return s + "|" + last;
	}

	static function neverRead():Int {
		var s = "";
		for (i in 0...3)
			s += piece(i);
		return calls;
	}

	static function unicode():String {
		var s = "é";
		for (word in ["日本", "😀", "naïve"]) {
			s += word;
			s += "·";
		}
		var b = new StringBuf();
		b.add("ü");
		b.addChar(0x1F600);
		b.addChar(233);
		b.addSub("日本語テキスト", 2, 3);
		b.addSub("😀😁😂", 1);
		return s + "|" + s.length + "|" + b.toString() + "|" + b.length;
	}

	static function bufLoop(n:Int):String {
		var b = new StringBuf();
		var point = new Point(3, 4);
		var missing:String = null;
		var dyn:Dynamic = "dyn"; // dynamic-usage-guard: allow fixture passes a Dynamic value to StringBuf.add
		for (i in 0...n) {
			b.add(i);
			b.add("w");
			b.add(missing);
			b.add(1.25);
			b.add(i % 2 == 0);
			b.add(point);
			b.add(dyn);
			b.addChar(44);
			b.addChar(65 + i);
			b.addSub("abcdef", i, 2);
			b.addSub("abcdef", 4);
			b.addSub("abcdef", 1, null);
		}
		var first = b.toString();
		var second = b.toString();
		return first + "|" + (first == second) + "|" + b.length;
	}

	static function bufReadBetweenAdds():String {
		var b = new StringBuf();
		var marks = "";
		for (i in 0...4) {
			b.add("ab");
			if (b.length > 4)
				marks += i;
		}
		return b.toString() + "|" + marks;
	}

	static function bufAddAfterToString():String {
		var b = new StringBuf();
		b.add("one");
		var first = b.toString();
		b.add("two");
		return first + "|" + b.toString();
	}

	static function bufEscapes():String {
		var passed = new StringBuf();
		passed.add("start:");
		fill(passed, 3);
		passed.add(":end");
		var holder = new Holder();
		for (i in 0...3)
			holder.buf.add(i);
		var stored = new StringBuf();
		stored.add("kept");
		holder.buf = stored;
		holder.buf.add("+field");
		var captured = new StringBuf();
		var addTo = (x:String) -> captured.add(x);
		for (i in 0...2)
			addTo("c" + i);
		return passed.toString() + "|" + holder.buf.toString() + "|" + stored.toString() + "|" + captured.toString();
	}

	static function bufNeverRead():Int {
		var b = new StringBuf();
		for (i in 0...3)
			b.add(piece(i));
		return calls;
	}

	/** A block whose last statement is an append is used as a value: the append is that value. **/
	static function appendAsBlockValue(k:Int, n:Int):String {
		var r = {
			var s = "a";
			s += "b";
		};
		var x = switch (k) {
			case 1:
				var s = "c";
				s += "d";
			case _:
				"e";
		};
		var y = if (n > 0) {
			var t = "t";
			t += n;
		} else "none";
		return r + "|" + x + "|" + y;
	}

	static function main() {
		Sys.println("operands=" + operands());
		Sys.println("starts=" + startsWithText(4));
		Sys.println("starts-empty=" + startsWithText(0));
		Sys.println("null-start=" + nullStart());
		Sys.println("read-inside=" + readInsideLoop());
		Sys.println("read-condition=" + readInCondition());
		Sys.println("closures=" + closureCaptures());
		Sys.println("passed=" + passedBetweenAppends());
		Sys.println("nested=" + nestedLoops());
		Sys.println("switch=" + switchAndEarlyExit(4));
		Sys.println("after-read=" + appendsAfterRead());
		Sys.println("self=" + selfReference());
		Sys.println("value=" + valuePosition());
		Sys.println("never-read=" + neverRead());
		Sys.println("unicode=" + unicode());
		Sys.println("buf=" + bufLoop(3));
		Sys.println("buf-read=" + bufReadBetweenAdds());
		Sys.println("buf-after=" + bufAddAfterToString());
		Sys.println("buf-escapes=" + bufEscapes());
		Sys.println("buf-never-read=" + bufNeverRead());
		Sys.println("block-value=" + appendAsBlockValue(1, 3) + " " + appendAsBlockValue(2, 0));
	}
}
