/**
	Without the runtime crate, the text of a generic value comes from the author's `Debug` bound
	(haxe_rust-oala): `Std.string` of a type parameter and of an enum that holds it must not ask for boxing.
**/
enum Wrap<T> {
	W(v:T);
}

class Main {
	@:rustGeneric("T: std::fmt::Debug")
	static function isOne<T>(value:T):Bool {
		return Std.string(value) == "1";
	}

	@:rustGeneric("T: std::fmt::Debug")
	static function wrapsOne<T>(value:T):Bool {
		return Std.string(W(value)) == "W(1)";
	}

	static function main():Void {
		if (isOne(1))
			wrapsOne(1);
	}
}
