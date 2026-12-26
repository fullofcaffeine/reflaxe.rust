class Registry<T> {
	public final byName:Map<String, T> = [];

	public function new() {}

	public function names():Array<String> {
		var found = [for (name => _ in byName) name];
		found.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return found;
	}

	public function find(test:T->Bool):Null<String> {
		for (name => value in byName)
			if (test(value))
				return name;
		return null;
	}
}

class Item {
	public var count:Int;

	public function new(count:Int)
		this.count = count;
}

/** Loops over the keys and values of maps (haxe_rust-82c4). **/
class Main {
	static function sorted(lines:Array<String>):String {
		lines.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return lines.join(" ");
	}

	static function main() {
		var ages = ["Ann" => 31, "Bob" => 7, "Cy" => 64];
		var total = 0;
		for (name => age in ages) {
			if (name == "Bob")
				continue;
			total += age;
		}
		Sys.println(total);
		Sys.println(sorted([for (name => age in ages) name + age]));

		// The loop keeps the entries that the map had when it started.
		var numbers = [1 => 10, 2 => 20, 3 => 30];
		var seen = 0;
		for (key => value in numbers) {
			seen += key * value;
			numbers.set(key + 100, value);
		}
		Sys.println(seen + " " + Lambda.count(numbers));

		// Objects in the map stay shared.
		var items = ["a" => new Item(1), "b" => new Item(2)];
		for (_ => item in items)
			item.count *= 10;
		Sys.println(items["a"].count + items["b"].count);

		var optional:Map<Int, Null<Int>> = [1 => 5, 2 => null];
		Sys.println(sorted([for (key => value in optional) key + (value == null ? "none" : "is" + value)]));

		var nested = ["x" => [1 => "one"], "y" => [2 => "two"]];
		var words = [];
		for (outer => inner in nested)
			for (key => word in inner)
				words.push(outer + key + word);
		Sys.println(sorted(words));

		// The body changes the key and the value, and closures keep them.
		var later:Array<() -> String> = [];
		for (key => value in ages) {
			value += 1;
			key = key + "!";
			later.push(() -> key + value);
		}
		Sys.println(sorted([for (show in later) show()]));

		// The same for the items of an array.
		var kept:Array<() -> Int> = [];
		for (index => number in [4, 5]) {
			index += 10;
			number *= 2;
			kept.push(() -> index * number);
		}
		Sys.println([for (show in kept) show()].join(" "));

		var registry = new Registry<Item>();
		registry.byName["k"] = new Item(3);
		registry.byName["l"] = new Item(4);
		Sys.println(registry.names().join(","));
		Sys.println(registry.find(item -> item.count == 4));
		Sys.println(registry.find(item -> item.count == 5) == null);

		var entries = ages.keyValueIterator();
		var count = 0;
		for (entry in entries)
			count += entry.value;
		Sys.println(count);
	}
}
