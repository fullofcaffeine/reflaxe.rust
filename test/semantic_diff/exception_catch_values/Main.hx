/**
	`catch (e:haxe.Exception)` catches every thrown value, as Haxe specifies (haxe_rust-875u). A value that
	is not an Exception arrives wrapped, with `message` set to `Std.string(value)`. It used to escape the
	catch and stop the program.
**/
class MyError extends haxe.Exception {}

class Thing {
	public function new() {}

	public function toString():String {
		return "thing";
	}
}

class Main {
	static function fail(kind:Int):Void {
		switch (kind) {
			case 0:
				throw "str";
			case 1:
				throw 42;
			case 2:
				throw new haxe.Exception("real");
			case 3:
				throw new MyError("mine");
			case 4:
				throw new Thing();
			case _:
				throw {code: 7};
		}
	}

	static function main() {
		for (kind in 0...6) {
			try {
				fail(kind);
			} catch (e:haxe.Exception) {
				// A thrown object's message is its Std.string text; Dynamic formatting of objects is haxe_rust-f3dc.
				Sys.println(kind + " caught" + (kind < 4 ? " " + e.message : ""));
			}
		}

		// A String catch before the Exception catch still gets strings first.
		for (kind in 0...3) {
			try {
				fail(kind);
			} catch (s:String) {
				Sys.println(kind + " string " + s);
			} catch (e:haxe.Exception) {
				Sys.println(kind + " exception " + e.message);
			}
		}

		// A subclass catch before the Exception catch.
		for (kind in 2...4) {
			try {
				fail(kind);
			} catch (m:MyError) {
				Sys.println(kind + " mine " + m.message);
			} catch (e:haxe.Exception) {
				Sys.println(kind + " base " + e.message);
			}
		}

		// Catches after an Exception catch can never run, but they still compile.
		try {
			fail(0);
		} catch (e:haxe.Exception) {
			Sys.println("first " + e.message);
		} catch (d:Dynamic) { // dynamic-usage-guard: allow fixture for a catch that follows an Exception catch
			Sys.println("never " + d);
		}

		// An unused catch variable, and an exception held in a base-typed variable.
		try {
			fail(1);
		} catch (unused:haxe.Exception) {
			Sys.println("unused");
		}
		var held:haxe.Exception = new MyError("held");
		try {
			throw held;
		} catch (e:haxe.Exception) {
			Sys.println("held " + e.message);
		}

		// Rethrown out of an inner catch and caught again.
		try {
			try {
				fail(0);
			} catch (e:haxe.Exception) {
				Sys.println("inner " + e.message);
				throw e;
			}
		} catch (outer:haxe.Exception) {
			Sys.println("outer " + outer.message);
		}
	}
}
