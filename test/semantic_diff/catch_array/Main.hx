/** `catch (e:Array<Dynamic>)` receives a thrown array, whatever its elements are. **/ // dynamic-usage-guard: allow Haxe allows only this element type in a catch
class Main {
	static function caught(run:Void->Void):String {
		try {
			run();
			return "nothing";
		} catch (e:Array<Dynamic>) { // dynamic-usage-guard: allow Haxe allows only this element type in a catch
			return "array of " + e.length + ", first " + e[0];
		} catch (e:String) {
			return "text " + e;
		} catch (e:Int) {
			return "number " + e;
		}
	}

	static function unused(run:Void->Void):String {
		try {
			run();
		} catch (_:Array<Dynamic>) { // dynamic-usage-guard: allow Haxe allows only this element type in a catch
			return "an array";
		}
		return "nothing";
	}

	static function main() {
		Sys.println(caught(() -> throw [1, 2]));
		Sys.println(caught(() -> throw ["a"]));
		Sys.println(caught(() -> throw [[1.5], [2.5]]));
		Sys.println(caught(() -> throw "plain"));
		Sys.println(caught(() -> throw 7));
		Sys.println(caught(() -> {}));
		Sys.println(unused(() -> throw [true]));
		try {
			unused(() -> throw "passes through");
		} catch (e:String) {
			Sys.println(e);
		}
	}
}
