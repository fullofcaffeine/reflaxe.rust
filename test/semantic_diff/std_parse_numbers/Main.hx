/**
	`Std.parseFloat` and `Std.parseInt` (haxe_rust-1f27).

	Haxe parses the longest numeric prefix after leading space, tab, newline, vertical tab, form
	feed, or carriage return, and a null string gives NaN or null. The inputs here are ones where
	`haxe --interp` and Haxe's cross-target `TestStd.hx` agree; the cases where only the
	interpreter differs (`"6e"`, `"1.2.3"`) are hxrt unit tests. NaN and very large or small values
	print differently per target, so they are shown through `Math.isNaN` or an exact comparison.
**/
class Box {
	public var text:Null<String>;

	public function new(text:Null<String>) {
		this.text = text;
	}
}

class Main {
	static function float(text:Null<String>):String {
		var value = Std.parseFloat(text);
		if (Math.isNaN(value))
			return "NaN";
		if (value == Math.POSITIVE_INFINITY)
			return "+inf";
		if (value == Math.NEGATIVE_INFINITY)
			return "-inf";
		if (value == 0 && 1 / value < 0)
			return "-0";
		return Std.string(value);
	}

	static function int(text:Null<String>):String {
		var value = Std.parseInt(text);
		return value == null ? "null" : Std.string(value);
	}

	static function shown(text:Null<String>):String {
		if (text == null)
			return "null";
		var out = new StringBuf();
		for (i in 0...text.length) {
			var code = StringTools.fastCodeAt(text, i);
			out.add(code < 32 || code > 126 ? "\\u" + StringTools.hex(code, 4) : text.charAt(i));
		}
		return out.toString();
	}

	static function main() {
		var inputs:Array<Null<String>> = [
			"0", "0.0", "0001", "0010", "65.3", "-1e10", ".5", ".005", "100x123", "12foo13", "5.3 ", "5.3 1", "12 x", "+123.45", "-123.45",
			"   5.2", " \t\n\x0b\x0c\r1.6", "  \t-1.6", "  \t+1.6", "1e5x", "  3.5e2abc",
			"-.5", "+1.", "5.", "1.e2", "-0", "-0.0", "0x1A", "-0x10", "1_000", "1,5", "7f", "00012", "1e400", "-1e400", "1e-400",
			"9007199254740993", "", "   ", ".", "-", "+", ".e1", "e5", "abcd", "a10", "++12.3", "+-12.3", "-+12.3",
			"--12.3", "+ 12.3", "- 12.3", "Infinity", "-Infinity", "inf", "NaN", " 12", "　" + "12", "١٢", "x12", "1 2",
			"0x10", "0XfF", " \t\n\x0b\x0c\r0xa", "2147483647", "2147483648", "-2147483648", "-2147483649", "0x", null
		];
		for (text in inputs)
			Sys.println("[" + shown(text) + "] float=" + float(text) + " int=" + int(text));

		// Very large, very small, and 17-digit values print differently per target, so they are compared.
		var exact:Array<{text:String, value:Float}> = [
			{text: "2.426670815e12", value: 2.426670815e12},
			{text: "2.426670815E+12", value: 2.426670815e12},
			{text: "2.426670815e-12", value: 2.426670815e-12},
			{text: "1154874.2868745863", value: 1154874.2868745863},
			{text: "4.9e-324", value: 4.9e-324},
			{text: "1.7976931348623157e308x", value: 1.7976931348623157e308}
		];
		for (c in exact)
			Sys.println("[" + c.text + "] exact=" + (Std.parseFloat(c.text) == c.value));

		var box = new Box(" 42.5kg");
		Sys.println("field float=" + Std.parseFloat(box.text) + " int=" + Std.parseInt(box.text));
		box.text = null;
		Sys.println("null field float NaN=" + Math.isNaN(Std.parseFloat(box.text)) + " int=" + Std.parseInt(box.text));
		var plain:String = "8.75 left";
		Sys.println("plain float=" + Std.parseFloat(plain) + " int=" + Std.parseInt(plain));
		var dynamicText:Dynamic = "4.25 m";
		Sys.println("dynamic float=" + Std.parseFloat(dynamicText) + " int=" + Std.parseInt(dynamicText));
		var dynamicNull:Dynamic = null;
		Sys.println("dynamic null float NaN=" + Math.isNaN(Std.parseFloat(dynamicNull)) + " int=" + Std.parseInt(dynamicNull));
	}
}
