/**
	An abstract whose non-inline methods box values into `Dynamic`.

	The implementation class of an abstract is a module type of its own and is also reached through
	the abstract. The representation analysis must record each `Dynamic` crossing in these methods
	once, or lowering finds a saved crossing it never consumes (haxe_rust-8r8a review).
**/
abstract Box(Dynamic) { // dynamic-usage-guard: allow fixture boxes values into Dynamic inside abstract methods.
	public inline function new(value:Dynamic) // dynamic-usage-guard: allow fixture boxes values into Dynamic inside abstract methods.
		this = value;

	public function put(number:Int):Dynamic { // dynamic-usage-guard: allow fixture boxes values into Dynamic inside abstract methods.
		var boxed:Dynamic = number; // dynamic-usage-guard: allow fixture boxes values into Dynamic inside abstract methods.
		return boxed;
	}

	public static function make(text:String):Dynamic { // dynamic-usage-guard: allow fixture boxes values into Dynamic inside abstract methods.
		var boxed:Dynamic = text; // dynamic-usage-guard: allow fixture boxes values into Dynamic inside abstract methods.
		var later = function():Dynamic return boxed; // dynamic-usage-guard: allow fixture boxes values into Dynamic inside abstract methods.
		return later();
	}

	@:from public static function fromInt(number:Int):Box {
		var boxed:Dynamic = number; // dynamic-usage-guard: allow fixture boxes values into Dynamic inside abstract methods.
		return new Box(boxed);
	}
}

class Main {
	static function main():Void {
		var box:Box = 3;
		var put:Dynamic = box.put(4); // dynamic-usage-guard: allow fixture boxes values into Dynamic inside abstract methods.
		Sys.println(Std.string(put));
		Sys.println(Std.string(Box.make("text")));
	}
}
