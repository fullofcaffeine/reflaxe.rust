/**
	Every `String` instance method gives the same result as Haxe on direct calls (haxe_rust-yzks):
	case conversion, `toString`, character access, search, splitting, and substrings, on locals, fields,
	call results, index reads, chains, and nullable receivers. Case conversion matches for ASCII,
	Latin-1, and Cyrillic letters. Full-Unicode special cases (letters that expand such as `ß`, titlecase
	digraphs, Georgian, final sigma, dotted I) follow Rust and JavaScript, differ from Haxe's
	interpreter, and are not pinned here.
**/
class Holder {
	public var name:String;

	public function new(name:String)
		this.name = name;
}

class Main {
	static function shout(text:String):String
		return text.toUpperCase();

	static function greeting():String
		return "hello";

	static function main() {
		var text = "a,bA";
		Sys.println(text.toUpperCase());
		Sys.println(text.toLowerCase());
		Sys.println(shout("mixed Case"));
		Sys.println("rue émile".toUpperCase());
		Sys.println("ÉCOLE".toLowerCase());
		Sys.println(text.toString());
		Sys.println(text.toString().length);
		Sys.println(text.charAt(1));
		Sys.println(text.charCodeAt(1));
		Sys.println(text.indexOf("b"));
		Sys.println(text.lastIndexOf("a"));
		Sys.println(text.split(",").length);
		Sys.println(text.substr(1, 2));
		Sys.println(text.substring(0, 1));
		Sys.println(text.length);
		var words = ["one", "two"];
		Sys.println(words[0].toUpperCase());
		var composed = (text + "!").toUpperCase();
		Sys.println(composed);
		Sys.println("привет".toUpperCase());

		// Field, call-result, index-read, and chained receivers.
		var holder = new Holder("Field");
		Sys.println(holder.name.toUpperCase());
		Sys.println(greeting().toString());
		Sys.println(words[1].toString());
		Sys.println(holder.name.toUpperCase().toLowerCase().toString());

		// A nullable receiver that holds a string, and one that holds null.
		var maybe:Null<String> = "maybe";
		Sys.println(maybe.toUpperCase());
		var missing:Null<String> = null;
		try {
			Sys.println(missing.toUpperCase());
		} catch (e:Dynamic) { // dynamic-usage-guard: allow fixture catches the null-receiver error of any type
			Sys.println("null upper throws");
		}
		try {
			Sys.println(missing.toString());
		} catch (e:Dynamic) { // dynamic-usage-guard: allow fixture catches the null-receiver error of any type
			Sys.println("null toString throws");
		}

		// Optional arguments.
		Sys.println("abcabc".indexOf("b", 2));
		Sys.println("abcabc".lastIndexOf("b", 3));
		Sys.println("abcdef".substr(2));
	}
}
