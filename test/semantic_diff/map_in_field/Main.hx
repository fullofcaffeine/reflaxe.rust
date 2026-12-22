enum Key {
	One(n:Int);
	Two;
}

class Text {
	/** A value as text; joining a String map entry directly is a separate metal bug (haxe_rust-x7n5 notes). **/
	public static function of(value:Null<String>):String
		return value == null ? "null" : value;
}

class Item {
	public var held:Map<Int, String> = [];
	public var other:Null<Item> = null;

	public function new() {}

	public function own(key:Int):String {
		held[key] = "own" + key;
		return Text.of(held[key]) + Text.of(held[key + 1]);
	}
}

/** `map[key]` on a map that is not a plain local (haxe_rust-x7n5). **/
class Main {
	static var ints:Map<String, Int> = new Map();
	static var log = "";

	static function make(step:String):Map<String, Int> {
		log += step;
		return ["m" => 5];
	}

	static function key(step:String):String {
		log += step;
		return "m";
	}

	static function through<K>(map:Map<String, Array<K>>, name:String):Int {
		return map[name].length;
	}

	static function main():Void {
		ints["a"] = 1;
		Sys.println(ints["a"] + " " + ints["b"]);
		ints["a"] = ints["a"] + 4;
		Sys.println(ints["a"]);

		var item = new Item();
		item.held[2] = "h";
		Sys.println(Text.of(item.held[2]) + item.own(1) + Text.of(item.held[1]));
		item.other = new Item();
		item.other.held[9] = "deep";
		Sys.println(Text.of(item.other.held[9]) + Text.of(item.held[9]));

		Sys.println(make("1")[key("2")] + log);

		var maps = [["x" => "first"], ["x" => "second"]];
		maps[1]["y"] = "added";
		Sys.println([for (entry in [maps[0]["x"], maps[1]["x"], maps[1]["y"], maps[0]["y"]]) Text.of(entry)].join(" "));

		var record = {byKey: [One(1) => 1.5, Two => 2.5], byItem: [item => true]};
		record.byKey[One(2)] = 3.5;
		Sys.println(record.byKey[One(1)] + record.byKey[One(2)] + record.byKey[Two]);
		Sys.println(record.byItem[item]);

		Sys.println(through(["l" => [1, 2, 3]], "l"));

		var view:haxe.Constraints.IMap<String, Int> = ints;
		view.set("v", 8);
		Sys.println(view.get("v") + ints["v"]);
		view = make("3");
		Sys.println(view.get("m"));

		var missing = new Item();
		try {
			missing.other.held[1] = "never";
		} catch (e:haxe.Exception) {
			Sys.println("null item");
		}
	}
}
