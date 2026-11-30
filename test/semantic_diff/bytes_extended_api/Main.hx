import haxe.io.Bytes;

class Main {
	/**
	 * Why: direct byte-to-text calls can bypass typed assignment conversions.
	 * What: require their declared String result at the real Dynamic boundary.
	 * How: reject null and compare standard stringification with literal text.
	 */
	static function expectText(label:String, value:Dynamic, expected:String):Void { // dynamic-usage-guard: allow Exercise declared String results at an actual Dynamic call boundary.
		if (value == null || Std.string(value) != expected)
			throw label + ": incorrect byte text conversion";
		Sys.println(label + "=" + expected);
	}

	static function main() {
		var filled = Bytes.alloc(4);
		filled.fill(0, 4, 0x2A);
		var fromHex = Bytes.ofHex("2a2a2a2a");
		Sys.println("compare=" + filled.compare(fromHex));
		Sys.println("hex=" + filled.toHex());

		var ints = Bytes.alloc(6);
		ints.setUInt16(0, 0x1234);
		ints.setInt32(2, 0x01020304);
		Sys.println("u16=" + ints.getUInt16(0));
		Sys.println("i32=" + ints.getInt32(2));

		var floats = Bytes.alloc(12);
		floats.setFloat(0, 1.5);
		floats.setDouble(4, 3.25);
		Sys.println("f=" + floats.getFloat(0));
		Sys.println("d=" + floats.getDouble(4));

		var text = Bytes.ofString("sunset");
		Sys.println("read=" + text.getString(1, 3));
		expectText("boxed-string", text.toString(), "sunset");
		expectText("boxed-source-encoding", Bytes.ofString("sunset", null).toString(), "sunset");
		expectText("boxed-substring", text.getString(1, 3), "uns");
		expectText("boxed-substring-encoding", text.getString(1, 3, null), "uns");
		expectText("boxed-hex", text.toHex(), "73756e736574");
		// Direct formatting must see the same String representation as boxing.
		expectText("formatted-string", Std.string(text.toString()), "sunset");
		expectText("formatted-substring", Std.string(text.getString(1, 3)), "uns");
		expectText("formatted-hex", Std.string(text.toHex()), "73756e736574");
	}
}
