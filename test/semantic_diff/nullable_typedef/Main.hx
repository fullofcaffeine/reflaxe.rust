typedef MaybeCount = Null<Int>;
typedef MaybeAgain = MaybeCount;
typedef MaybeRatio = Null<Float>;
typedef MaybeFlag = Null<Bool>;
typedef MaybeText = Null<String>;
typedef Maybe<T> = Null<T>;
typedef MaybeNode = Null<Node>;

enum Color {
	Red;
	Blue;
}

class Node {
	public var next:MaybeNode;
	public var count:MaybeCount;
	public var ratio:MaybeRatio = 1.5;

	public function new(count:MaybeCount) {
		this.count = count;
	}
}

/** A typedef for a nullable type behaves like `Null<T>` written out (haxe_rust-5mno). **/
class Main {
	static var shared:MaybeCount;

	static function next(value:MaybeCount):MaybeCount
		return value == null ? null : value + 1;

	static function orElse(value:Maybe<Int>, other:Int):Int
		return value == null ? other : value;

	static function optional(?value:MaybeCount, flag:MaybeFlag = true):String
		return value + "," + flag;

	static function describe(color:Maybe<Color>):String
		return switch (color) {
			case null: "none";
			case Red: "red";
			case Blue: "blue";
		}

	static function main():Void {
		var one:MaybeCount = null;
		Sys.println(one == null);
		one = 3;
		Sys.println(one);
		var again:MaybeAgain = one;
		again = next(again);
		Sys.println(again);
		Sys.println(next(null) == null);
		Sys.println(orElse(null, 7) + orElse(5, 7));
		Sys.println(optional());
		Sys.println(optional(4, null));

		var list:Array<MaybeCount> = [1, null];
		list.push(null);
		list.push(2);
		list[4] = 9;
		Sys.println(list[1] == null);
		Sys.println(list[3]);
		var sum = 0;
		for (item in list)
			if (item != null)
				sum += item;
		Sys.println(sum);

		var ratio:MaybeRatio = 0.5;
		var flag:MaybeFlag = null;
		var text:MaybeText = null;
		Sys.println(ratio);
		Sys.println(flag == null);
		Sys.println(text == null);
		ratio = null;
		text = "t";
		Sys.println(ratio == null);
		Sys.println(text);
		Sys.println(describe(null) + describe(Red) + describe(Blue));

		var node = new Node(null);
		Sys.println(node.count == null);
		Sys.println(node.next == null);
		Sys.println(node.ratio);
		node.next = new Node(8);
		node.count = node.next.count;
		Sys.println(node.count);
		Sys.println(shared == null);
		shared = 6;
		Sys.println(shared);

		var map = new Map<String, MaybeCount>();
		map.set("a", null);
		map.set("b", 2);
		Sys.println(map.exists("a") + " " + map.get("b"));
		var record:{n:MaybeCount} = {n: null};
		Sys.println(record.n == null);
		record.n = 5;
		Sys.println(record.n);
		var add = (value:MaybeCount) -> value == null ? 0 : value + 10;
		Sys.println(add(null) + add(1));
	}
}
