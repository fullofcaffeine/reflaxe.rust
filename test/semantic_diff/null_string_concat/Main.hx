class Main {
	static function main() {
		var maybe:String = null;
		Sys.println("concat=" + maybe);
		Sys.println("stdString=" + Std.string(maybe));
		// Printing null and the text "null" produces the same characters. Check
		// the returned value before another formatter can hide the distinction.
		var text = Std.string(maybe);
		if (text == null || text != "null")
			throw "Std.string(null String) must return non-null text";
		Sys.println("text-length=" + text.length);
		var present = "value";
		var presentText = Std.string(present);
		if (presentText != present)
			throw "Std.string must preserve present String contents";
		Sys.println("present=" + presentText);
	}
}
