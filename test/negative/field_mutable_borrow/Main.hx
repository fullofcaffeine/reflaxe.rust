/** A mutable borrow of a class field would swap copies and leave the fields unchanged (haxe_rust-jw7a). */
@:native("std::mem")
extern class NativeMemory {
	@:native("swap")
	static function swapInt(left:rust.MutRef<Int>, right:rust.MutRef<Int>):Void;
}

class Point {
	public var x:Int;

	public function new(x:Int) {
		this.x = x;
	}
}

class Main {
	static function main() {
		var a = new Point(1);
		var b = new Point(2);
		NativeMemory.swapInt(a.x, b.x);
		Sys.println(a.x + "," + b.x);
	}
}
