enum Color {
	Red;
	Green;
}

enum Wrap<T> {
	Empty;
	Held(value:T);
}

interface Named {
	function name():String;
}

class Item implements Named {
	public function new() {}

	public function name():String
		return "item";
}

class Special extends Item {}

class Bag<T> {
	var items:Array<T> = [];

	public function new() {}

	public function add(item:T):Bag<T> {
		items.push(item);
		return this;
	}

	public function indexOf(item:T):Int {
		for (i in 0...items.length)
			if (items[i] == item)
				return i;
		return -1;
	}

	public function count(item:T):Int {
		var found = 0;
		for (other in items)
			if (item != other)
				found++;
		return items.length - found;
	}
}

/** Its own code compares nothing: the bag it holds does. **/
class Shelf<T> {
	var bag:Bag<T> = new Bag();

	public function new() {}

	public function put(item:T):Bool {
		if (bag.indexOf(item) >= 0)
			return false;
		bag.add(item);
		return true;
	}
}

class Cell<T> {
	var value:Null<T>;

	public function new() {}

	/** Stores the value and says whether it changed. **/
	public function set(next:T):Bool {
		if (value == next)
			return false;
		value = next;
		return true;
	}
}

/** `==` and `!=` on values of a type parameter (haxe_rust-72j8). **/
class Main {
	static function same<T>(a:T, b:T):Bool
		return a == b;

	static function differs<T>(a:T, b:T):Bool
		return !same(a, b);

	static function sameWrap<T>(a:Wrap<T>, b:T):Bool
		return switch (a) {
			case Empty: false;
			case Held(value): value == b;
		};

	static function twice():Int
		return 2;

	static function main():Void {
		Sys.println(same(1, 1) + " " + same(1, 2) + " " + differs(1.5, 1.5) + " " + same(true, false));
		Sys.println(same("ab", "a" + "b") + " " + same("a", "b"));
		Sys.println(same(Red, Red) + " " + same(Red, Green));
		var item = new Item();
		var special = new Special();
		Sys.println(same(item, item) + " " + same(item, new Item()) + " " + same(item, special) + " " + same(special, special));
		var named:Named = item;
		var other:Named = new Item();
		Sys.println(same(named, named) + " " + same(named, other));
		var list = [1, 2];
		Sys.println(same(list, list) + " " + same(list, [1, 2]));
		var record = {x: 1};
		Sys.println(same(record, record) + " " + same(record, {x: 1}));
		var f = twice;
		Sys.println(same(f, f));
		Sys.println(sameWrap(Held(3), 3) + " " + sameWrap(Held("a"), "b") + " " + sameWrap(Empty, 1));
		var none:Null<Int> = null;
		var one:Null<Int> = 1;
		Sys.println(same(none, none) + " " + same(none, one) + " " + same(one, one));

		var numbers = new Bag<Int>().add(3).add(4).add(3);
		Sys.println(numbers.indexOf(4) + " " + numbers.indexOf(9) + " " + numbers.count(3));
		var words = new Bag<String>().add("a").add("b");
		Sys.println(words.indexOf("b") + " " + words.count("c"));
		var items = new Bag<Item>().add(item).add(special);
		Sys.println(items.indexOf(special) + " " + items.indexOf(new Item()));
		var shelf = new Shelf<String>();
		Sys.println(shelf.put("x") + " " + shelf.put("x") + " " + shelf.put("y"));

		var cell = new Cell<Int>();
		Sys.println(cell.set(0) + " " + cell.set(0) + " " + cell.set(1));
		var text = new Cell<String>();
		Sys.println(text.set("a") + " " + text.set("a") + " " + text.set("b"));
		var held = new Cell<Item>();
		Sys.println(held.set(item) + " " + held.set(item) + " " + held.set(special));
	}
}
