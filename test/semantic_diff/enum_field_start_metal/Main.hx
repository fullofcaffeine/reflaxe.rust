/**
	Class fields whose enum type has constructor arguments (haxe_rust-j7ya, haxe_rust-63u6). The object
	exists before the constructor assigns such a field, and Rust needs a value for it until then.
**/
enum Tree {
	Leaf(value:Int);
	Node(left:Int, name:String);
}

enum Nested {
	Wrap(tree:Tree);
}

enum Chain<T> {
	Link(value:T, next:Chain<T>);
	End;
}

enum Rich {
	Loop(inner:Rich, again:Array<Rich>);
	Full(item:Item, list:Array<Int>, call:Int->String, data:{size:Int}, maybe:Null<Int>, ratio:Float, on:Bool);
}

class Item {
	public static var made:Int = 0;

	public var name:String;

	public function new(name:String) {
		made++;
		this.name = name;
	}
}

class Mixed {
	public var rich:Rich;
	public var chain:Chain<Tree>;

	public function new(item:Item) {
		var list = [1, 2];
		list.push(3);
		rich = Full(item, list, (n) -> "n" + n, {size: 4}, null, 1.5, true);
		chain = Link(Leaf(1), End);
	}
}

class Base {
	public function new() {}

	public function name():String {
		return "base";
	}
}

class Derived extends Base {
	override public function name():String {
		return "derived";
	}
}

interface Named {
	function name():String;
}

enum Poly {
	First(base:Base);
	Maybe(base:Null<Base>, named:Null<Named>, bytes:haxe.io.Bytes);
}

enum Only {
	Held(base:Base, count:Int);
}

enum Gen<T> {
	One(value:T);
}

enum Color {
	Red;
	Green;
}

class GenHolder<T> {
	public var held:Gen<T>;

	public function new(value:T) {
		Sys.println("holder");
		held = One(value);
	}

	public function inner():T {
		return switch (held) {
			case One(value): value;
		};
	}
}

class IntHolder extends GenHolder<Int> {
	public function new(value:Int) {
		super(value);
	}
}

abstract class Node {
	public var kind:Tree;

	function new() {}

	public function show():String {
		return Std.string(kind);
	}
}

class NumberNode extends Node {
	public function new() {
		super();
		kind = Leaf(21);
	}
}

class Paths {
	public var poly:Poly;
	public var only:Only;
	public var nested:Gen<Gen<Array<Int>>>;
	public var color:Color;
	public var tree:Tree = Leaf(8);
	public var later:Null<Color>;

	public function new(base:Base, mode:Int) {
		Sys.println("body runs");
		poly = First(base);
		only = Held(base, mode);
		nested = One(One([mode]));
		if (mode == 0) {
			color = Red;
		} else try {
			if (mode > 5)
				throw "big";
			color = Green;
		} catch (e:String) {
			color = Red;
		}
	}
}

class Tried {
	public var color:Color;
	public var only:Only;

	public function new(base:Base, mode:Int) {
		only = Held(base, mode);
		try {
			if (mode == 0) {
				color = Red;
				return;
			}
			if (mode == 1)
				throw "one";
			color = Green;
		} catch (e:String) {
			color = Red;
		}
		only = Held(new Base(), mode);
	}
}

class Early {
	public var color:Color;
	public var only:Only;

	public function new(base:Base, mode:Int) {
		color = Red;
		only = Held(base, mode);
		if (mode == 0)
			return;
		color = Green;
	}
}

class EarlyChild extends Early {
	public var last:Color;

	public function new(base:Base, mode:Int) {
		super(base, mode);
		if (mode == 1) {
			last = Red;
			return;
		}
		last = Green;
	}
}

class Odd {
	public var tree:Tree;
	public var nested:Nested;
	public var run:Int->Int;
	public var count:Int;
	public var maybe:Null<Tree>;

	public function new(seed:Int) {
		count = seed + 1;
		run = (n) -> n + count;
		if (seed > 1)
			tree = Node(seed, "big");
		else
			tree = Leaf(seed);
		nested = Wrap(tree);
	}

	public function describe():String {
		return switch (tree) {
			case Leaf(value): "leaf " + value;
			case Node(left, name): "node " + left + " " + name;
		};
	}

	public function grow():Void {
		tree = Node(count, describe());
	}
}

class Holder<T> {
	public var value:T;

	public function new(value:T) {
		this.value = value;
	}
}

class TreeHolder extends Holder<Tree> {
	public var extra:Tree;

	public function new(tree:Tree) {
		super(tree);
		extra = Leaf(9);
	}
}

class Main {
	static function text(tree:Tree):String {
		return switch (tree) {
			case Leaf(value): "leaf " + value;
			case Node(left, name): "node " + left + " " + name;
		};
	}

	static function main():Void {
		var small = new Odd(1);
		var big = new Odd(5);
		Sys.println(small.describe() + ", " + big.describe() + ", " + big.run(1) + ", " + (big.maybe == null));
		small.grow();
		big.maybe = small.tree;
		Sys.println(small.describe() + ", " + text(big.maybe));
		Sys.println(switch (big.nested) {
			case Wrap(tree): text(tree);
		});
		var holder = new TreeHolder(Node(3, "held"));
		Sys.println(text(holder.value) + ", " + text(holder.extra));
		holder.value = Leaf(4);
		Sys.println(text(holder.value) + ", " + text(new Holder<Tree>(Leaf(5)).value));

		var mixed = new Mixed(new Item("only"));
		Sys.println(switch (mixed.rich) {
			case Loop(_, _): "loop";
			case Full(item, list, call, data, maybe, ratio, on): item.name + list.length + call(2) + data.size + (maybe == null) + ratio + on;
		});
		Sys.println(switch (mixed.chain) {
			case Link(value, End): text(value);
			case _: "other";
		});
		Sys.println(Item.made);
		for (mode in 0...3) {
			var tried = new Tried(new Derived(), mode);
			Sys.println(Std.string(tried.color) + switch (tried.only) {
				case Held(base, count): base.name() + count;
			});
			var early = new EarlyChild(new Derived(), mode);
			Sys.println(Std.string(early.color) + Std.string(early.last) + switch (early.only) {
				case Held(base, count): base.name() + count;
			});
		}
		var numbers = new IntHolder(6);
		Sys.println(numbers.inner() + switch (numbers.held) {
			case One(value): value;
		});
		Sys.println(new GenHolder<String>("text").inner() + new NumberNode().show());
		for (mode in [0, 1, 9]) {
			var paths = new Paths(new Derived(), mode);
			Sys.println(switch (paths.poly) {
				case First(base): base.name();
				case Maybe(_, _, _): "maybe";
			});
			var kept = paths.only;
			paths.only = Held(new Base(), mode + 1);
			Sys.println([kept, paths.only].map(value -> switch (value) {
				case Held(base, count): base.name() + count;
			}).join(","));
			Sys.println(Std.string(paths.color) + text(paths.tree) + (paths.later == null) + switch (paths.nested) {
				case One(One(list)): list[0];
			});
		}
	}
}
