/**
	Names that the program never reads must not give Rust warnings: parameters, loop variables, and the
	copies that an inlined abstract operator leaves behind (haxe_rust-uqn9).
**/
abstract Level(Int) to Int {
	inline public function new(value) this = value;

	@:op(A++) inline function next():Level return new Level(this = this < 100 ? this + 1 : 100);
}

class Greeter {
	public function new() {}

	public function greet(name:String):String return "hello";
}

class LoudGreeter extends Greeter {
	override public function greet(name:String):String return name + super.greet(name);
}

class Main {
	static function call(f:(Int, String) -> Int):Int return f(1, "abc");

	static function second(first:Int, value:Int):Int return value;

	function new() {}

	function answer(question:String):Int return 42;

	static function main() {
		var level = new Level(99);
		level++;
		level++;
		Sys.println((level : Int));
		for (item in [1, 2]) Sys.println("each");
		for (i in 0...2) Sys.println("step");
		for (key => value in ["a" => 1]) Sys.println(value);
		for (key => value in ["a" => 1]) Sys.println(key);
		for (index => value in [4]) Sys.println(index);
		Sys.println(call((number, text) -> number) + call((number, text) -> text.length));
		Sys.println([1, 2].map(item -> 7).length);
		Sys.println(new LoudGreeter().greet("Ann "));
		Sys.println(second(1, 2) + new Main().answer("why"));
	}
}
