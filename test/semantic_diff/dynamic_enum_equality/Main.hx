/**
	Enum values held in Dynamic (haxe_rust-ltz5). Comparing two of them always gave false, even for the
	same constructor without arguments or for a copy of one Dynamic. Covers `==`, `!=`, Array<Dynamic>
	search, nested and object arguments, and values of different enums, types and null.

	Haxe compares constructors with arguments by identity, so two separately built `Rgb(1)` values are
	not equal there. Generated enums are plain Rust values and compare by content, typed or Dynamic
	(haxe_rust-3tqm), so this program leaves that one case out.
**/
enum Color {
	Rgb(r:Int, name:String);
	Red;
	Blue;
}

enum Shade {
	Red;
	Wrap(c:Color, inner:Shade);
}

class Box {
	public function new() {}
}

enum Holder {
	Held(b:Box);
}

class Main {
	static function same(a:Dynamic, b:Dynamic):Bool { // dynamic-usage-guard: allow this test compares enum values held in Dynamic
		return a == b;
	}

	static function main():Void {
		var color = Rgb(1, "one");
		var first:Dynamic = color; // dynamic-usage-guard: allow this test compares enum values held in Dynamic
		var second:Dynamic = color; // dynamic-usage-guard: allow this test compares enum values held in Dynamic
		var copy:Dynamic = first; // dynamic-usage-guard: allow this test compares enum values held in Dynamic
		Sys.println("value " + (first == second) + " " + (first == copy) + " " + (first != second));
		Sys.println("plain " + same(Color.Red, Color.Red) + " " + same(Color.Red, Blue));
		Sys.println("arguments " + same(color, Rgb(2, "one")) + " " + same(color, Color.Red));
		Sys.println("other enum " + same(Color.Red, Shade.Red));
		var nested = Wrap(color, Shade.Red);
		Sys.println("nested " + same(nested, nested) + " " + same(nested, Wrap(Blue, Shade.Red)));
		var held = Held(new Box());
		Sys.println("object " + same(held, held) + " " + same(held, Held(new Box())));
		Sys.println("other types " + same(Color.Red, 1) + " " + same("Red", Color.Red) + " " + same(Color.Red, null));
		var list:Array<Dynamic> = [1, color, Blue]; // dynamic-usage-guard: allow this test searches an Array<Dynamic> for enum values
		Sys.println("search " + list.indexOf(first) + " " + list.indexOf(Blue) + " " + list.indexOf(Color.Red) + " " + list.contains(second));
	}
}
