class Pet {
	public var name:String;

	public function new(name:String)
		this.name = name;
}

/**
	`catch (e:String)` receives the errors of the runtime as well as thrown text (haxe_rust-zu3x).

	The wording of a runtime error differs between Haxe targets, so only its presence is printed.
**/
class Main {
	static function attempt(label:String, run:Void->Int):Void {
		var result = try {
			"value " + run();
		} catch (e:String) {
			"text " + (e == "mine" ? e : "from the runtime " + (e.length > 0));
		} catch (e:Int) {
			"number " + e;
		}
		Sys.println(label + ": " + result);
	}

	static function missing():Null<Pet>
		return null;

	static function main():Void {
		attempt("fine", () -> 1);
		attempt("null", () -> missing().name.length);
		attempt("thrown", () -> throw "mine");
		attempt("number", () -> throw 7);
		var nested = try {
			try {
				"length " + missing().name.length;
			} catch (e:Int) {
				"number " + e;
			}
		} catch (e:String) {
			"outer " + (e.length > 0);
		}
		Sys.println(nested);
	}
}
