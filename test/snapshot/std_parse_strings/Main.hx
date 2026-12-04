/**
	`Std.parseFloat` / `Std.parseInt` argument shapes (haxe_rust-1f27).

	A plain metal `String` is passed as `&str`; a portable `HxString` or a metal `Null<String>`
	(`Option<String>`) goes through `as_deref()` to the nullable parsers, so null gives NaN or null.
**/
class Reading {
	public var label:String;
	public var raw:Null<String>;

	public function new(label:String, raw:Null<String>) {
		this.label = label;
		this.raw = raw;
	}
}

class Main {
	static function describe(value:Float):String {
		return Math.isNaN(value) ? "NaN" : Std.string(value);
	}

	static function main() {
		var plain:String = " 12.5 km";
		Sys.println("plain " + describe(Std.parseFloat(plain)) + " " + Std.parseInt(plain));

		var maybe:Null<String> = "6e";
		Sys.println("maybe " + describe(Std.parseFloat(maybe)) + " " + Std.parseInt(maybe));
		maybe = null;
		Sys.println("maybe null " + describe(Std.parseFloat(maybe)) + " " + Std.parseInt(maybe));

		var readings = [new Reading("a", "1.2.3"), new Reading("b", "0x1F rest"), new Reading("c", null), new Reading("d", " 7")];
		var total = 0.0;
		for (r in readings) {
			var value = Std.parseFloat(r.raw);
			if (!Math.isNaN(value))
				total += value;
			Sys.println(r.label + " " + describe(value) + " " + Std.parseInt(r.raw));
		}
		Sys.println("total " + total);
		Sys.println("label " + Std.parseInt(readings[0].label));
	}
}
