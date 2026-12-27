/** A text that already is a Haxe string is passed on without a conversion. A Rust string still needs one. **/
class Label {
	public final text:String;

	public function new(text:String)
		this.text = text;

	public function shout():String
		return text.toUpperCase();
}

class Main {
	static function quoted(text:String):String
		return '"' + text + '"';

	static function same(text:String):String
		return text;

	static function pick(first:Bool, a:String, b:String):String
		return first ? a : same(b);

	static function named(kind:Int, other:String):String
		return switch (kind) {
			case 0: "zero";
			case 1: other;
			case _: quoted(other);
		}

	static function built(parts:Array<String>):String {
		var out = "";
		for (part in parts)
			out += part;
		return out;
	}

	static function main() {
		var text = "a";
		Sys.println(quoted(same(text)) + quoted(text));
		Sys.println(pick(true, text, "b") + pick(false, text, "b"));
		Sys.println(named(0, text) + named(1, text) + named(2, text));
		Sys.println(built([text, new Label(text).shout()]));
		var later = () -> quoted(text);
		Sys.println(later() + new Label(same("x")).text);
	}
}
