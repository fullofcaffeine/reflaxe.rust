package tools;

class Reporter {
	public static function report():String {
		Main.label = Main.label + "!";
		return Main.label + ":" + Std.string(Main.next() + Main.count);
	}
}
