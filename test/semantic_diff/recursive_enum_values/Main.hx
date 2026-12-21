/**
	Recursive enums build and run (haxe_rust-ldbv): a binary search tree built by insertion and walked
	in order, an expression tree with a nullable recursive argument, a generic linked list walked in a
	loop, a class field holding a tree, a nested pattern on a recursive argument, constructors used as
	function values, and enums that refer to themselves with other type arguments.
**/
enum Tree {
	Leaf;
	Node(left:Tree, value:Int, right:Tree);
	Wrap(inner:Tree);
}

enum Odd<T> {
	ONil;
	OCons(head:T, tail:Odd<Int>);
}

enum Pair<A, B> {
	PNil;
	PCons(a:A, b:B, rest:Pair<B, A>);
}

enum Expr {
	Num(n:Int);
	Add(a:Expr, b:Expr);
	Neg(e:Expr);
	Let(name:String, value:Expr, body:Null<Expr>);
}

enum Chain<T> {
	End;
	Link(head:T, tail:Chain<T>);
}

class Holder {
	public var tree:Tree;

	public function new(tree:Tree) {
		this.tree = tree;
	}
}

class Main {
	static function insert(t:Tree, v:Int):Tree {
		return switch (t) {
			case Leaf: Node(Leaf, v, Leaf);
			case Node(l, x, r): v < x ? Node(insert(l, v), x, r) : Node(l, x, insert(r, v));
			case Wrap(inner): Wrap(insert(inner, v));
		}
	}

	static function sum(t:Tree):Int {
		return switch (t) {
			case Leaf: 0;
			case Node(l, x, r): sum(l) + x + sum(r);
			case Wrap(inner): sum(inner);
		}
	}

	static function inorder(t:Tree, out:Array<Int>):Void {
		switch (t) {
			case Leaf:
			case Node(l, x, r):
				inorder(l, out);
				out.push(x);
				inorder(r, out);
			case Wrap(inner):
				inorder(inner, out);
		}
	}

	static function eval(e:Expr):Int {
		return switch (e) {
			case Num(n): n;
			case Add(a, b): eval(a) + eval(b);
			case Neg(inner): -eval(inner);
			case Let(_, value, body): body == null ? eval(value) : eval(value) * 10 + eval(body);
		}
	}

	static function length(c:Chain<String>):Int {
		var n = 0;
		var cur = c;
		while (true) {
			switch (cur) {
				case End:
					return n;
				case Link(_, tail):
					n++;
					cur = tail;
			}
		}
	}

	static function apply(f:Tree->Tree, t:Tree):Tree {
		return f(t);
	}

	static function oddLength<T>(o:Odd<T>):Int {
		return switch (o) {
			case ONil: 0;
			case OCons(_, tail): 1 + oddLength(tail);
		}
	}

	static function main():Void {
		var t = Leaf;
		for (v in [5, 2, 8, 1, 9, 3])
			t = insert(t, v);
		var out = [];
		inorder(t, out);
		Sys.println(sum(t) + " " + out.join(","));
		var h = new Holder(t);
		h.tree = insert(h.tree, 7);
		Sys.println(sum(h.tree));
		var e = Add(Num(2), Neg(Let("x", Num(3), null)));
		Sys.println(eval(e) + " " + eval(Let("y", Num(1), Add(Num(4), Num(5)))));
		var c:Chain<String> = Link("a", Link("b", Link("c", End)));
		Sys.println(length(c));
		switch (e) {
			case Add(Num(n), _): Sys.println("starts with " + n);
			case _: Sys.println("other");
		}
		Sys.println(t == t);
		var make = Node;
		var built = make(Leaf, 1, make(Leaf, 2, Leaf));
		var wrapped = [Leaf, built].map(Wrap);
		Sys.println(sum(built) + " " + sum(apply(Wrap, built)) + " " + wrapped.length + " " + sum(wrapped[1]));
		var o:Odd<String> = OCons("a", OCons(1, OCons(2, ONil)));
		Sys.println(oddLength(o));
		var p:Pair<String, Int> = PCons("x", 1, PCons(2, "y", PNil));
		switch (p) {
			case PCons(a, b, PCons(c, d, _)): Sys.println(a + b + c + d);
			case _: Sys.println("other");
		}
	}
}
