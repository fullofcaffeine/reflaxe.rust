// Reads past the end of an array whose elements have no null of their own, where the reader accepts null.
interface Step { function name():String; }
class Walk implements Step { public function new() {} public function name() return "walk"; }
class Run extends Walk { override function name() return "run"; }
enum Mode { Slow; Fast(n:Int); }

class Main {
	static function text(value:Null<String>):String
		return value == null ? "none" : "<" + value + ">";

	static function find(steps:Array<Step>, at:Int):Null<Step>
		return steps[at];

	static function main() {
		var parts = "key".split(":");
		Sys.println(text(parts[1]) + text(parts[0]));
		var value:Null<String> = parts[7];
		Sys.println(value == null);
		value = parts[0];
		Sys.println(value);
		var record:{name:String, arg:Null<String>} = {name: parts[0], arg: parts[1]};
		Sys.println(record.arg == null);
		Sys.println((find([new Walk()], 3) == null) + " " + find([new Walk()], 0).name());
		var walks:Array<Walk> = [new Run()];
		var none:Null<Walk> = walks[walks.length];
		Sys.println(none == null);
		var modes = [Slow, Fast(2)];
		var mode:Null<Mode> = modes[-1];
		Sys.println(mode == null);
		mode = modes[1];
		Sys.println(mode);
		Sys.println(parts[4] ?? "other");
	}
}
