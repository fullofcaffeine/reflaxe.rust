import haxe.ds.IntMap;
import haxe.ds.StringMap;

/** `for (key => value in ...)` over untyped values yields the values themselves (haxe_rust-yurk). **/
class Main {
	static function each<V>(map:StringMap<V>, count:V->Int):Int {
		var total = 0;
		for (key => value in map)
			total += count(value) + key.length;
		var pairs = map.keyValueIterator();
		while (pairs.hasNext()) {
			var pair = pairs.next();
			total += count(pair.value) * 1000;
		}
		return total;
	}

	static function weigh<V>(list:Array<V>, count:V->Int):Int {
		var total = 0;
		for (index => value in list)
			total += count(value) * (index + 1);
		return total;
	}

	static function main():Void {
		var any = new IntMap<Dynamic>(); // dynamic-usage-guard: allow the test is about untyped values
		any.set(3, true);
		for (key => value in any)
			Sys.println(key + "=" + value + " " + (value == true));

		var named = new StringMap<Dynamic>(); // dynamic-usage-guard: allow the test is about untyped values
		named.set("none", null);
		for (key => value in named)
			Sys.println(key + "=" + value + " " + (value == null));
		named.set("none", "text");
		for (key => value in named)
			Sys.println(Std.isOfType(value, String) + " " + value);

		var list:Array<Dynamic> = [1, "two", null]; // dynamic-usage-guard: allow the test is about untyped values
		for (index => value in list)
			Sys.println(index + "=" + value);

		var pairs = named.keyValueIterator();
		var pair = pairs.next();
		pair.value = 2.5;
		Sys.println(pair.key + pair.value + named.get("none"));

		var kind = (value:Dynamic) -> value == null ? 1 : Std.isOfType(value, String) ? 20 : 300; // dynamic-usage-guard: allow the test is about untyped values
		named.set("number", 1);
		named.set("empty", null);
		Sys.println(each(named, kind) + " " + weigh(list, kind));
		Sys.println(each(["a" => 5, "b" => 6], value -> value));

		var typed = ["a" => [1, 2]];
		for (key => value in typed)
			Sys.println(key + value.length);
	}
}
