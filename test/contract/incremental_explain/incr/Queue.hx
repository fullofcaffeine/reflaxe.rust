package incr;

/** Its private array is stored in the object, until other code can reach it (haxe_rust-bx11). **/
class Queue {
	final waiting:Array<Int> = [];

	public function new() {}

	public function add(item:Int):Int {
		waiting.push(item);
		return waiting.length;
	}
}
