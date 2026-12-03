/**
	String methods and `length` on a `Dynamic` value that holds a string give Haxe's results
	(haxe_rust-i39e). The receiver is evaluated once and checked for null before the arguments, and each
	argument is evaluated once. `Json.parse` data is the common source of such values.
**/
class Main {
	static var calls = 0;

	static function counted(v:Dynamic):Dynamic { // dynamic-usage-guard: allow fixture passes a Dynamic argument
		calls++;
		return v;
	}

	static function main() {
		var d:Dynamic = "a,bA"; // dynamic-usage-guard: allow fixture receiver is Dynamic by design
		Sys.println(d.length);
		Sys.println(d.toUpperCase());
		Sys.println(d.toLowerCase());
		Sys.println(d.toString());
		Sys.println(d.charAt(1));
		Sys.println(d.charCodeAt(1));
		Sys.println(d.charCodeAt(9));
		Sys.println(d.indexOf("b"));
		Sys.println(d.indexOf("a", 1));
		Sys.println(d.lastIndexOf("a"));
		Sys.println(d.lastIndexOf("A", 2));
		Sys.println(d.split(",").length);
		Sys.println(d.substr(1, 2));
		Sys.println(d.substr(1));
		Sys.println(d.substring(3, 1));

		// Each argument is evaluated once, and a Dynamic argument passes through.
		Sys.println(d.charAt(counted(2)));
		Sys.println(calls);

		// Typed results.
		var upper:String = d.toUpperCase();
		Sys.println(upper.length);
		var parts:Array<String> = d.split(",");
		Sys.println(parts[1]);
		Sys.println(d.split(",")[1]);
		var first:String = d.split(",")[0];
		Sys.println(first);
		Sys.println(d.split(","));
		d.toString();
		var index:Int = d.indexOf(",");
		Sys.println(index + 1);

		// Json.parse data.
		var record:Dynamic = haxe.Json.parse('{"name":"ada","tags":["x","y","z"]}'); // dynamic-usage-guard: allow fixture reads Json.parse data
		Sys.println(record.name.toUpperCase());
		Sys.println(record.name.length);
		Sys.println(record.tags.length);
		Sys.println(record.name.substring(1));

		// A null receiver and a wrong argument type throw catchable errors.
		var missing:Dynamic = null; // dynamic-usage-guard: allow fixture checks a null Dynamic receiver
		try {
			Sys.println(missing.toUpperCase());
		} catch (e:Dynamic) { // dynamic-usage-guard: allow fixture catches the null-receiver error
			Sys.println("null receiver throws");
		}
		try {
			Sys.println(d.charAt("x"));
		} catch (e:Dynamic) { // dynamic-usage-guard: allow fixture catches the wrong-argument error
			Sys.println("wrong argument throws");
		}
	}
}
