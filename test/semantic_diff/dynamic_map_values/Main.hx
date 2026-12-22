typedef Info = {name:String, data:Map<String, Dynamic>}; // dynamic-usage-guard: allow the test is about untyped map values

enum Key {
	One(n:Int);
	Two;
}

class Item {
	public var id:Int;
	public var extra:Map<String, Dynamic> = new Map(); // dynamic-usage-guard: allow the test is about untyped map values

	public function new(id:Int) {
		this.id = id;
	}
}

/** A map whose values are untyped, in every place that can create one (haxe_rust-n3la). **/
class Main {
	static var shared:Map<String, Dynamic> = new Map(); // dynamic-usage-guard: allow the test is about untyped map values

	static function build(count:Int):Map<String, Dynamic> { // dynamic-usage-guard: allow the test is about untyped map values
		var out = new Map<String, Dynamic>(); // dynamic-usage-guard: allow the test is about untyped map values
		for (index in 0...count)
			out["k" + index] = index;
		return out;
	}

	static function empty():Map<String, Dynamic> // dynamic-usage-guard: allow the test is about untyped map values
		return new Map();

	static function size(map:Map<String, Dynamic>):Int // dynamic-usage-guard: allow the test is about untyped map values
		return [for (key in map.keys()) key].length;

	static function main():Void {
		var first = new Map<String, Dynamic>(); // dynamic-usage-guard: allow the test is about untyped map values
		first.set("number", 1);
		first["text"] = "s";
		first["none"] = null;
		Sys.println(first.get("number") + " " + first["text"] + " " + first.exists("none") + " " + first["none"] + " " + first["missing"]);
		first.remove("none");
		Sys.println(size(first));

		var second:Map<Int, Dynamic> = new Map(); // dynamic-usage-guard: allow the test is about untyped map values
		second[3] = true;
		Sys.println(second[3]);

		var literal:Map<String, Dynamic> = ["k" => 1, "l" => "two"]; // dynamic-usage-guard: allow the test is about untyped map values
		Sys.println(literal["l"]);

		shared["q"] = 2.5;
		Sys.println(shared["q"]);

		var info:Info = {name: "n", data: first};
		Sys.println(info.name + info.data["text"]);

		var item = new Item(7);
		item.extra["self"] = item.id;
		Sys.println(item.extra["self"]);

		Sys.println(size(build(3)) + size(empty()) + size(new Map()));
		var inner = () -> {
			var held = new Map<String, Dynamic>(); // dynamic-usage-guard: allow the test is about untyped map values
			held["in"] = "closure";
			return held;
		};
		Sys.println(inner()["in"]);

		var byKey = new Map<Key, Dynamic>(); // dynamic-usage-guard: allow the test is about untyped map values
		byKey[One(1)] = "one";
		byKey[Two] = 2;
		Sys.println(byKey[One(1)] + " " + byKey[Two]);

		var byItem = new Map<Item, Dynamic>(); // dynamic-usage-guard: allow the test is about untyped map values
		byItem[item] = "object";
		Sys.println(byItem[item]);

		var nested = new Map<String, Map<String, Dynamic>>(); // dynamic-usage-guard: allow the test is about untyped map values
		nested["a"] = build(2);
		nested["b"] = new Map();
		Sys.println(nested["a"]["k1"] + " " + size(nested["b"]));
	}
}
