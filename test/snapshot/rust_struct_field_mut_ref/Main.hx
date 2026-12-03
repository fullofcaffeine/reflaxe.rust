/**
	A `@:rustStruct` field of a struct local is a real Rust place, so it can be passed as `rust.MutRef`
	and the change reaches the struct; the local becomes `let mut` (haxe_rust-jw7a). Class fields are
	rejected instead (test/negative/field_mutable_borrow).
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

class Main {
	static function main() {
		var p = new Pair(1, 2);
		var q = new Pair(3, 4);
		NativeMemory.swapInt(p.a, q.b);
		Sys.println(p.a + "," + q.b);
	}
}
