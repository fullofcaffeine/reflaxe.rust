/** `super` calls into classes and methods whose Rust names have underscores. Rust warnings are errors here. **/
class Fn {
	public function new() {}

	public function run(value:Int):Int
		return value + 1;

	function _step(value:Int):Int
		return value * 2;

	function __deep(value:Int):Int
		return value - 3;

	public function all(value:Int):Int
		return __deep(_step(run(value)));
}

class Loop extends Fn {
	override public function run(value:Int):Int
		return super.run(value) * 10;

	override function _step(value:Int):Int
		return super._step(value) + 1;

	override function __deep(value:Int):Int
		return super.__deep(value) * super._step(1);
}

class Main {
	static function main() {
		var plain = new Fn();
		var loop:Fn = new Loop();
		Sys.println(plain.all(4) + " " + loop.all(4));
	}
}
