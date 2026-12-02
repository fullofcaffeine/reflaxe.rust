/**
	A `@:rustStruct` held in a class field is read as a copy, so a mutable borrow of its field would
	swap the copy and lose the write (haxe_rust-jw7a). Only a struct local or `this` in a `&mut self`
	struct method is a real place.
**/
@:native("std::mem")
extern class NativeMemory {
	@:native("swap")
	static function swapInt(left:rust.MutRef<Int>, right:rust.MutRef<Int>):Void;
}

@:rustStruct
final class Pair {
	public var a:Int;
	public var b:Int;

	public function new(a:Int, b:Int) {
		this.a = a;
		this.b = b;
	}
}

class Holder {
	public var pair:Pair;

	public function new() {
		pair = new Pair(1, 2);
	}
}

class Main {
	static function main() {
		var holder = new Holder();
		var other = new Pair(3, 4);
		NativeMemory.swapInt(holder.pair.a, other.b);
		Sys.println(holder.pair.a + "," + other.b);
	}
}
