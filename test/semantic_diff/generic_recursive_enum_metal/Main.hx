import haxe.ds.Option;

enum Tree<T> {
	Leaf;
	Node(left:Tree<T>, value:T, right:Tree<T>);
}

enum Chain<T> {
	End;
	Link(value:T, next:Option<Chain<T>>);
}

class Base {
	public var tag:String;

	public function new(tag:String)
		this.tag = tag;
}

class Sub extends Base {}

class Main {
	static function insert<T>(tree:Tree<T>, value:T, before:(T, T) -> Bool):Tree<T>
		return switch tree {
			case Leaf: Node(Leaf, value, Leaf);
			case Node(left, held, right):
				before(value, held) ? Node(insert(left, value, before), held, right) : Node(left, held, insert(right, value, before));
		}

	static function walk<T>(tree:Tree<T>, visit:T->Void):Void
		switch tree {
			case Leaf:
			case Node(left, value, right):
				walk(left, visit);
				visit(value);
				walk(right, visit);
		}

	static function depth<T>(tree:Tree<T>):Int
		return switch tree {
			case Leaf: 0;
			case Node(left, _, right): 1 + (depth(left) > depth(right) ? depth(left) : depth(right));
		}

	static function mapTree<T, R>(tree:Tree<T>, change:T->R):Tree<R>
		return switch tree {
			case Leaf: Leaf;
			case Node(left, value, right): Node(mapTree(left, change), change(value), mapTree(right, change));
		}

	static function measure<T>(tree:Tree<T>):String {
		var twice = depth(tree) + depth(tree);
		var count = 0;
		walk(tree, _ -> count++);
		return twice + "/" + count;
	}

	static function length<T>(chain:Chain<T>):Int
		return switch chain {
			case End: 0;
			case Link(_, None): 1;
			case Link(_, Some(next)): 1 + length(next);
		}

	static function both<T>(option:Option<T>, fallback:T):Array<T>
		return [orElse(option, fallback), orElse(option, fallback)];

	static function orElse<T>(option:Option<T>, fallback:T):T
		return switch option {
			case Some(value): value;
			case None: fallback;
		}

	static function main() {
		var tree:Tree<Base> = Leaf;
		for (item in [new Base("b"), new Sub("a"), new Base("d"), new Sub("c")])
			tree = insert(tree, item, (a, b) -> a.tag < b.tag);
		var tags = [];
		walk(tree, item -> tags.push(item.tag));
		Sys.println(tags.join(",") + " " + measure(tree));
		var lengths = mapTree(tree, item -> item.tag.charCodeAt(0));
		var sum = 0;
		walk(lengths, code -> sum += code);
		Sys.println(sum + " " + depth(lengths));
		Sys.println(length(Link("x", Some(Link("y", None)))) + " " + length((End : Chain<Int>)));
		Sys.println(both(Some("s"), "none").join("-") + " " + both(None, 4).join("-"));
	}
}
