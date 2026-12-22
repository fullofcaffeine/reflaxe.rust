typedef Pair<A, B> = {first:A, second:B};
typedef Table<T> = Map<String, T>;
typedef Same<T> = T;

/** Types that contain themselves with smaller arguments, such as a map of maps (haxe_rust-gku6). **/
class Main {
	static var byName:Map<String, Map<String, Int>> = new Map();

	static function fill(names:Array<String>):Map<String, Map<Int, String>> {
		var out:Map<String, Map<Int, String>> = new Map();
		for (index in 0...names.length) {
			var inner:Map<Int, String> = new Map();
			inner.set(index, names[index]);
			out.set(names[index], inner);
		}
		return out;
	}

	static function main():Void {
		var inner:Map<String, Int> = new Map();
		inner.set("i", 5);
		byName.set("o", inner);
		Sys.println(byName.get("o").get("i"));

		Sys.println(fill(["a", "b"]).get("b").get(1));

		var deep:Map<Int, Map<Int, Map<Int, Bool>>> = new Map();
		deep.set(1, new Map());
		deep.get(1).set(2, new Map());
		deep.get(1).get(2).set(3, true);
		Sys.println(deep.get(1).get(2).get(3));

		var tables:Table<Table<Float>> = new Map();
		tables.set("t", new Map());
		tables.get("t").set("x", 1.5);
		Sys.println(tables.get("t").get("x"));

		var pair:Pair<Pair<Int, String>, Pair<String, Int>> = {first: {first: 1, second: "s"}, second: {first: "t", second: 2}};
		Sys.println(pair.first.first + pair.first.second + pair.second.first + pair.second.second);

		var same:Same<Same<Int>> = 4;
		Sys.println(same);
	}
}
