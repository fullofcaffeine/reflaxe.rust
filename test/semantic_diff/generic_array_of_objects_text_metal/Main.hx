// Text of arrays that hold generic objects, records and enum values.
class Box<T> { public final v:T; public function new(v:T) this.v = v; public function toString() return "Box(" + v + ")"; }
class Plain<T> { public var v:T; public function new(v:T) this.v = v; }
class Named<T> extends Box<T> { final name:String; public function new(name:String, v:T) { super(v); this.name = name; } override public function toString() return name + "=" + v; }
enum Tree<T> { Leaf(v:T); Node(l:Tree<T>, r:Tree<T>); }
class Main {
	static function boxes<A>(a:A):String return "" + [new Box(a)];
	static function nested<A>(a:A):String return "" + [[new Box(a)], []];
	static function records<A>(a:A):String return "" + [{v: a}];
	static function one<A>(a:A):String return "" + {v: [a]};
	static function trees<A>(a:A):String return "" + [Node(Leaf(a), Leaf(a))];
	static function joined<A>(a:A):String return [new Box(a), new Named("n", a)].join("+") + [{v: a}].join(",");
	static function std<A>(a:A):String return Std.string([new Named("s", a)]);
	static function plain<A>(a:A):String return "" + [new Plain(a)];
	static function print<A>(items:Array<{key:String, value:A}>):Void Sys.println(items);
	static function main() {
		Sys.println(boxes(1) + boxes("a") + boxes(2.5) + boxes([1, 2]));
		Sys.println(nested(true) + nested("x"));
		Sys.println(records(1) + records("r") + one(3) + one("o"));
		Sys.println(trees(4) + trees("t"));
		Sys.println(joined(5) + joined("j"));
		Sys.println(std(6) + plain(1) + plain("p"));
		print([{key: "a", value: 1}]); print([{key: "b", value: "two"}]);
	}
}
