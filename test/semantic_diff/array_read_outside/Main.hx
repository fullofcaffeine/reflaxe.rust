/**
	Reading an array outside its bounds gives null for every type that has null.

	Why: Haxe guarantees that array access never throws. The generated Rust used to index the
	storage directly, so such a read ended the program and `catch` could not receive it.

	What: reads at the length, far past the end, and at -1, from arrays that stay local and from
	arrays that are passed around. Int, Float and Bool are covered by the `array_read_outside_basic`
	snapshot, because the interpreter answers null for them and a static target answers zero.
**/
class Leaf {
	public var n:Int;

	public function new(n:Int)
		this.n = n;
}

class Shape {
	public var n:Int;

	public function new(n:Int)
		this.n = n;

	public function size():Int
		return n;
}

class Square extends Shape {
	override public function size():Int
		return n * n;
}

interface Named {
	function name():String;
}

class Person implements Named {
	public function new() {}

	public function name():String
		return "person";
}

class Main {
	static var calls = 0;

	static function index(i:Int):Int {
		calls++;
		return i;
	}

	static function shared(texts:Array<String>, leaves:Array<Leaf>, shapes:Array<Shape>, named:Array<Named>, rows:Array<Array<Int>>):Void {
		for (i in [1, 40, -1])
			Sys.println('shared $i ' + (texts[i] == null) + (leaves[i] == null) + (shapes[i] == null) + (named[i] == null) + (rows[i] == null));
		Sys.println("inside " + texts[0] + leaves[0].n + shapes[0].size() + named[0].name() + rows[0].length);
	}

	static function main() {
		shared(["a"], [new Leaf(1)], [new Square(3)], [new Person()], [[1, 2]]);

		var texts = ["x", "y"];
		var leaves = [new Leaf(4)];
		var shapes:Array<Shape> = [new Square(5)];
		var counts:Array<Null<Int>> = [7];
		for (i in [2, 90, -1])
			Sys.println('local $i ' + (texts[i] == null) + (leaves[i] == null) + (shapes[i] == null) + (counts[i] == null));

		var text = texts[index(5)];
		Sys.println("once " + (text == null) + " " + calls);

		var leaf = leaves[3];
		try {
			Sys.println(leaf.n);
		} catch (e:haxe.Exception) {
			Sys.println("caught field");
		}
		try {
			Sys.println(shapes[3].size());
		} catch (e:haxe.Exception) {
			Sys.println("caught call");
		}
		var rows = [[1]];
		try {
			Sys.println(rows[2][0]);
		} catch (e:haxe.Exception) {
			Sys.println("caught nested");
		}
		if (leaves[1] == null)
			leaves[1] = new Leaf(9);
		Sys.println(leaves.length + " " + leaves[1].n);
	}
}
