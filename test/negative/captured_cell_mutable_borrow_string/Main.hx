/** A mutable borrow of a captured String would take from a copy and silently lose the change. */
@:native("std::mem")
extern class NativeMemory {
	@:native("take")
	static function takeString(value:rust.MutRef<String>):String;
}

class Main {
	static function main() {
		var text = "kept";
		function reset():Void {
			text = "reset";
		}
		reset();
		var taken = NativeMemory.takeString(text);
		Sys.println(taken + "," + text);
	}
}
