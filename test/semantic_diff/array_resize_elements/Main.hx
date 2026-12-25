// `resize` on arrays whose elements have no Rust default.
interface Step { function name():String; }
class Walk implements Step { public function new() {} public function name() return "walk"; }
class Run extends Walk { override function name() return "run"; }
enum Mode { Slow; Fast(n:Int); }

class Main {
	final steps:Array<Step> = [new Walk(), new Run(), new Walk()];

	function new() {}

	static function main() {
		var main = new Main();
		main.steps.resize(2);
		Sys.println([for (s in main.steps) s.name()]);
		main.steps.resize(0);
		Sys.println(main.steps.length);
		var walks:Array<Walk> = [new Run(), new Walk()];
		walks.resize(1);
		Sys.println(walks.length + walks[0].name());
		var modes = [Slow, Fast(2), Fast(3)];
		modes.resize(2);
		Sys.println(modes);
		var texts = ["a", "b"];
		texts.resize(1);
		Sys.println(texts);
		var functions = [() -> 1, () -> 2];
		functions.resize(1);
		Sys.println(functions[0]() + functions.length);
		var numbers = [1, 2];
		numbers.resize(4);
		Sys.println(numbers.length);
	}
}
