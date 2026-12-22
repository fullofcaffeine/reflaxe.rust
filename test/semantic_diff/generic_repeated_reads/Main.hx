/** A generic function may read a value of its type parameter more than once (haxe_rust-0ie2). **/
class Item {
	public var name:String;

	public function new(name:String) {
		this.name = name;
	}
}

class Tools {
	public static function find<T>(list:Array<T>, test:T->Bool):Null<T> {
		for (value in list)
			if (test(value))
				return value;
		return null;
	}

	public static function twice<T>(value:T):Array<T> {
		return [value, value];
	}

	public static function local<T>(value:T, change:T->T):Array<T> {
		var kept = value;
		var next = change(kept);
		var both = [kept, next];
		both.push(kept);
		return both;
	}

	public static function outer<T>(value:T, count:Int):Array<T> {
		var all = twice(value);
		for (index in 0...count)
			all.push(value);
		return all;
	}

	public static function choose<T>(first:T, second:T, flag:Bool):Array<T> {
		var picked = flag ? first : second;
		return [picked, first];
	}


	public static function nested<T>(value:T):T {
		return twice(value)[1];
	}

	public static function guarded<T>(value:T, fail:Bool):Array<T> {
		try {
			if (!fail)
				return [value];
			throw "failed";
		} catch (e:String) {
			return [value, value];
		}
	}

	public static function once<T>(value:T):T {
		return value;
	}

	public static function best<T>(list:Array<T>, better:T->T->Bool):T {
		var found = list[0];
		for (value in list)
			if (better(value, found))
				found = value;
		return found;
	}

	public static function pair<A, B>(left:A, right:B, use:A->B->String):String {
		return use(left, right) + use(left, right);
	}

	public static function fill<V>(map:Map<String, V>, keys:Array<String>, value:V):Int {
		for (key in keys)
			map.set(key, value);
		return Lambda.count(map);
	}

	public static function record<T>(value:T):{first:T, second:T} {
		return {first: value, second: value};
	}
}

class Holder<T> {
	public var items:Array<T> = [];

	public function new() {}

	public function add(value:T):Holder<T> {
		items.push(value);
		items.push(value);
		return this;
	}

	public function mix<U>(value:T, other:U, join:T->U->String):String {
		add(value);
		return join(value, other) + join(value, other);
	}
}

class Main {
	static function main():Void {
		Sys.println(Tools.find([1, 2, 3], v -> v > 1));
		Sys.println(Tools.find(["a", "bb"], v -> v.length > 1));
		var item = new Item("one");
		var same = Tools.twice(item);
		same[0].name = "changed";
		Sys.println(same[1].name + (same[0] == item));
		Sys.println(Tools.local("x", v -> v + "y").join(","));
		Sys.println(Tools.local(2, v -> v * 5).join(","));
		Sys.println(Tools.outer("o", 2).join("") + Tools.outer([1], 1).length);
		Sys.println(Tools.choose("f", "s", false).join(",") + Tools.choose(1.5, 2.5, true).join(","));

		Sys.println(Tools.nested("n") + Tools.once("!"));
		Sys.println(Tools.guarded("g", true).length + Tools.guarded(1, false).length);
		Sys.println(Tools.best([3, 9, 4], (a, b) -> a > b));
		Sys.println(Tools.best(["pear", "fig"], (a, b) -> a.length < b.length));
		Sys.println(Tools.pair("n", 4, (a, b) -> a + b));
		Sys.println(Tools.fill(new Map<String, String>(), ["a", "b"], "v"));
		var record = Tools.record(item);
		Sys.println(record.first == record.second);
		var holder = new Holder<String>();
		Sys.println(holder.mix("h", 7, (a, b) -> a + b) + holder.items.length);
	}
}
