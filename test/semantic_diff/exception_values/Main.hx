// Values that are not exceptions, caught as `haxe.Exception` and `haxe.ValueException`.
import haxe.Exception;
import haxe.ValueException;

class Failure extends Exception {}

class Main {
	static function raise(kind:Int):Void {
		switch (kind) {
			case 0: throw "text";
			case 1: throw 12;
			case 2: throw new Failure("failure");
			case 3: throw new ValueException("wrapped");
			case 4: throw {code: 7};
			case _:
		}
	}

	static function root(kind:Int):String {
		try {
			raise(kind);
		} catch (e:Exception) {
			var value = Std.downcast(e, ValueException);
			return e.message + " " + Std.isOfType(e, ValueException) + " " + (value == null ? "-" : Std.string(value.value));
		}
		return "none";
	}

	static function typed(kind:Int):String {
		try {
			raise(kind);
		} catch (e:Failure) {
			return "Failure " + e.message;
		} catch (e:ValueException) {
			return "ValueException " + e.message + " " + Std.string(e.value);
		}
		return "none";
	}

	static function mixed(kind:Int):String {
		try {
			raise(kind);
		} catch (e:String) {
			return "String " + e;
		} catch (e:ValueException) {
			return "ValueException " + e.message;
		} catch (e:Exception) {
			return "Exception " + e.message;
		}
		return "none";
	}

	static function rethrown(kind:Int):String {
		try {
			try {
				raise(kind);
			} catch (e:Exception) {
				throw e;
			}
		} catch (text:String) {
			return "String " + text;
		} catch (number:Int) {
			return "Int " + number;
		} catch (e:Exception) {
			return "Exception " + e.message;
		}
		return "none";
	}

	static function main() {
		for (kind in 0...6) {
			Sys.println(root(kind));
			Sys.println(typed(kind));
			// Haxe's interpreter also gives the text of a `ValueException` that the program made itself to `catch (e:String)`.
			if (kind != 3)
				Sys.println(mixed(kind));
			// It loses a rethrown record.
			if (kind < 3)
				Sys.println(rethrown(kind));
		}
		try {
			typed(2);
			try raise(2) catch (e:ValueException) Sys.println("wrong");
		} catch (e:Failure) {
			Sys.println("passed on " + e.message);
		}
	}
}
