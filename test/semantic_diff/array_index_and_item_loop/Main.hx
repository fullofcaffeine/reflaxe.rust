class Item {
	public var name:String;

	public function new(name:String)
		this.name = name;
}

class Shelf<T> {
	final items:Array<T> = [];

	public function new() {}

	public function put(item:T):Void
		items.push(item);

	public function each(use:(Int, T) -> Void):Void
		for (index => item in items)
			use(index, item);

	public function find(test:T->Bool):Int {
		for (index => item in items)
			if (test(item))
				return index;
		return -1;
	}
}

/** Loops over the index and the item of an array (haxe_rust-ytik). **/
class Main {
	static final describe = function(words:Array<String>):String {
		var text = "";
		for (index => word in words)
			text += index + word;
		return text;
	};

	static function main() {
		var numbers = [5, 7, 9];
		var total = 0;
		for (index => number in numbers) {
			if (number == 7)
				continue;
			total += index * number;
		}
		Sys.println(total);

		// The loop sees items that its body adds, and keeps the array it started with.
		var growing = [1, 2];
		for (index => number in growing) {
			if (index < 3)
				growing.push(number * 10);
			if (index == 1)
				growing = [99];
			Sys.println(index + ": " + number);
		}
		Sys.println(growing.join(","));

		var items = [new Item("a"), new Item("b")];
		for (index => item in items)
			item.name += index;
		for (_ => item in items)
			Sys.println(item.name);

		// Nested loops, and closures that keep their own index.
		var later:Array<() -> String> = [];
		for (row => line in [["x", "y"], ["z"]])
			for (column => cell in line)
				later.push(() -> row + "," + column + "=" + cell);
		for (index => show in later)
			Sys.println(index + " " + show());

		var optional:Array<Null<Int>> = [1, null, 3];
		for (index => value in optional)
			Sys.println(index + (value == null ? " none" : " " + value));

		var shelf = new Shelf<String>();
		shelf.put("p");
		shelf.put("q");
		shelf.each((index, item) -> Sys.println(index + item));
		Sys.println(shelf.find(item -> item == "q"));

		var doubled = [for (index => number in numbers) index + number * 2];
		Sys.println(doubled.join(" "));
		Sys.println(describe(["k", "l"]));
		var stored = numbers.keyValueIterator();
		Sys.println(stored.next().value);
	}
}
