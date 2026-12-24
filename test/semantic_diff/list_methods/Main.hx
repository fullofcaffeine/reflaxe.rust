class Item {
	public var n:Int;

	public function new(n:Int)
		this.n = n;

	public function toString():String
		return "i" + n;
}

/** Every method of Haxe's List (haxe_rust-l3tz). **/
class Main {
	static function main():Void {
		var list = new List<Int>();
		Sys.println(list.isEmpty() + " " + list.length + " " + list);
		Sys.println((list.first() == null) + " " + (list.last() == null) + " " + (list.pop() == null));
		list.add(2);
		list.add(3);
		list.push(1);
		list.push(0);
		list.add(4);
		Sys.println(list.toString() + " " + list.length + " " + list.join("-"));
		Sys.println(list.first() + " " + list.last());
		Sys.println([for (x in list) x * 10]);
		for (index => value in list)
			Sys.println(index + ":" + value);
		Sys.println(list.map(x -> "n" + x));
		Sys.println(list.filter(x -> x % 2 == 0));
		Sys.println(list.remove(0) + " " + list.remove(3) + " " + list.remove(9) + " " + list);
		Sys.println(list.pop() + " " + list.pop() + " " + list.length);
		list.add(5);
		list.push(6);
		Sys.println(list + " " + list.isEmpty());
		list.clear();
		Sys.println(list + " " + list.length + " " + (list.pop() == null));
		list.push(7);
		Sys.println(list.first() == list.last());

		var twice = new List<String>();
		for (word in ["a", "b", "a", "c"])
			twice.add(word);
		Sys.println(twice.remove("a") + " " + twice + " " + twice.length);

		var queue = new List<Int>();
		var sum = 0;
		for (i in 0...1000) {
			queue.add(i);
			queue.add(-i);
			var next:Null<Int> = queue.pop();
			if (next != null)
				sum += next * i;
		}
		Sys.println(sum + " " + queue.length + " " + queue.first() + " " + queue.last());
		for (i in 0...500)
			queue.push(i);
		while (queue.length > 3)
			queue.pop();
		Sys.println(queue);

		var items = new List<Item>();
		var one = new Item(1);
		items.add(one);
		items.push(new Item(2));
		Sys.println(items + " " + items.remove(new Item(1)) + " " + items.remove(one) + " " + items);
		var top:Null<Item> = items.pop();
		Sys.println(top.n + " " + (items.pop() == null));

		var maybe = new List<Null<Int>>();
		maybe.add(null);
		maybe.add(3);
		Sys.println((maybe.first() == null) + " " + maybe.last() + " " + maybe.length);
		Sys.println((maybe.pop() == null) + " " + maybe.pop() + " " + maybe.length);
	}
}
