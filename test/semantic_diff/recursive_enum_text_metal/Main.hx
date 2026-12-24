/**
	Text of recursive enum values (haxe_rust-a5e5 with haxe_rust-ldbv). A recursive argument is stored
	behind a shared pointer, and a nullable one behind an optional shared pointer. Neither may show in
	the text: `Std.string`, concatenation and interpolation print the constructor and its arguments.
**/
enum Tree {
	Leaf;
	Node(left:Tree, value:Int, right:Tree);
}

enum Expr {
	Num(n:Int);
	Neg(e:Expr);
	Let(name:String, value:Expr, body:Null<Expr>);
}

enum Chain<T> {
	End;
	Link(head:T, tail:Chain<T>);
}

enum Odd<T> {
	ONil;
	OCons(head:T, tail:Odd<Int>);
}

class Main {
	static function main():Void {
		var tree = Node(Node(Leaf, 1, Leaf), 2, Leaf);
		Sys.println(Std.string(tree));
		Sys.println("tree=" + tree);
		var open:Expr = Let("x", Neg(Num(3)), null);
		var full:Expr = Let("y", Num(4), Num(5));
		Sys.println('$open $full');
		var chain:Chain<String> = Link("a", Link("b", End));
		Sys.println("chain=" + chain);
		var odd:Odd<String> = OCons("s", OCons(7, ONil));
		Sys.println(Std.string(odd));
		Sys.println(Std.string([tree, Leaf]));
	}
}
