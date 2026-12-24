import haxe.ds.StringMap;

class Item {
	public var name:String;
	public function new(name:String) this.name = name;
}

enum Shape { Dot; Line(length:Int); }

/** `T` is compared with null, and a missing `Null<T>` is returned as a `T`. **/
class Slot<T> {
	var held:Null<T>;
	public var changes = 0;
	public function new() {}
	public function put(value:T):T {
		if (value == null) held = null; else held = value;
		changes++;
		return value;
	}
	public function get():T return held;
	public function isNull(value:T):Bool return null == value;
	public function isSet(value:T):Bool return value != null;
}

class Stack<T> {
	var items:Array<T> = [];
	public function new() {}
	public function push(value:T):Void items.push(value);
	public function pop():T return items.pop();
}

class Main {
	static function find<T>(map:StringMap<T>, key:String):T return map.get(key);

	static function first<T>(values:Array<T>, test:T->Bool):T {
		for (value in values) if (test(value)) return value;
		return null;
	}

	static function main() {
		var arrays = new Slot<Array<Int>>();
		Sys.println(arrays.get() == null);
		arrays.put([1, 2]);
		Sys.println(arrays.get().length);
		arrays.put(null);
		Sys.println(arrays.get() == null);
		Sys.println(arrays.isNull([1]) + " " + arrays.isNull(null) + " " + arrays.isSet(null));

		var items = new Slot<Item>();
		Sys.println(items.get() == null);
		items.put(new Item("a"));
		Sys.println(items.get().name);

		var numbers = new Slot<Int>();
		numbers.put(4);
		Sys.println(numbers.get() + " " + numbers.isNull(4) + " " + numbers.isSet(4));

		var maybe = new Slot<Null<Int>>();
		Sys.println(maybe.get() == null);
		maybe.put(5);
		Sys.println(maybe.get());

		var shapes = new Slot<Shape>();
		shapes.put(Line(2));
		Sys.println(shapes.get());

		var functions = new Slot<Int->Int>();
		Sys.println(functions.get() == null);
		functions.put(x -> x + 1);
		Sys.println(functions.get()(1));

		var stack = new Stack<Item>();
		stack.push(new Item("top"));
		Sys.println(stack.pop().name);
		Sys.println(stack.pop() == null);

		var map = new StringMap<Item>();
		map.set("k", new Item("kept"));
		Sys.println(find(map, "k").name);
		Sys.println(find(map, "none") == null);
		Sys.println(first([new Item("x"), new Item("y")], i -> i.name == "y").name);
		Sys.println(first([new Item("x")], i -> i.name == "z") == null);
	}
}
