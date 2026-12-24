/**
	Metal: reading an array outside its bounds.

	A type with null in metal (a class without subclasses, an array, `Null<T>`) reads as null. A Rust
	`String` has no null, so the read throws an error that `catch` receives instead of ending the program.
	The interpreter gives null for the String, so both answers are printed as "no text".
**/
class Leaf {
	public var n:Int;

	public function new(n:Int)
		this.n = n;
}

class Main {
	static function text(items:Array<String>, i:Int):String {
		try {
			var found:Null<String> = items[i];
			return found == null ? "no text" : found;
		} catch (e:haxe.Exception) {
			return "no text";
		}
	}

	static function shared(leaves:Array<Leaf>, rows:Array<Array<Int>>, counts:Array<Null<Int>>):Void {
		for (i in [1, 40, -1])
			Sys.println('shared $i ' + (leaves[i] == null) + (rows[i] == null) + (counts[i] == null));
	}

	static function main() {
		shared([new Leaf(1)], [[1, 2]], [3]);
		var names = ["a", "b"];
		Sys.println(text(names, 1) + " " + text(names, 2) + " " + text(names, -1));

		var leaves = [new Leaf(4)];
		for (i in [1, 90, -1])
			Sys.println('local $i ' + (leaves[i] == null));
		var leaf = leaves[3];
		try {
			Sys.println(leaf.n);
		} catch (e:haxe.Exception) {
			Sys.println("caught field");
		}
	}
}
