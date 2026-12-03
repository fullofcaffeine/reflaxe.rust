import tools.Reporter;

/**
	Other classes can use the main class's statics (haxe_rust-9gey): they are crate-root items in
	`main.rs`, so calls, reads, writes, and function values from any module use the crate-root path,
	whatever order the classes are compiled in.
**/
class Counter {
	public static function bump():Int {
		Main.count++;
		Main.count += 2;
		return Main.next() + Main.count;
	}

	public static function viaValue():Int {
		var f = Main.next;
		return f() * 2;
	}

	public static function viaClosure():Int {
		var add = (n:Int) -> Main.next() + n + Main.limit;
		return add(1);
	}
}

class Main {
	public static var count = 0;
	public static var label = "main";
	public static var limit(get, set):Int;
	static var storedLimit = 7;

	static function get_limit():Int
		return storedLimit;

	static function set_limit(value:Int):Int
		return storedLimit = value;

	public static function next():Int {
		return 100;
	}

	static function main() {
		Sys.println(Counter.bump());
		Sys.println(count);
		Sys.println(Counter.viaValue());
		Sys.println(Reporter.report());
		Sys.println(label);
		Main.limit = 9;
		Sys.println(Counter.viaClosure());
	}
}
