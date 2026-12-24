/**
	A value of a class type parameter `T` used more than once in a generic class (haxe_rust-ybdn): it is
	stored in a field and pushed to an array, passed to a method and then stored, and kept in a local and
	returned. Each later use must still see the value, for String, Int, class and array instantiations.
**/
class Item {
	public var name:String;

	public function new(name:String) {
		this.name = name;
	}
}

class Store<T> {
	public var value:T;
	public var history:Array<T>;

	public function new(first:T) {
		value = first;
		history = [first];
	}

	public function set(v:T):Void {
		value = v;
		history.push(v);
	}

	public function twice(v:T):Array<T> {
		var copy = v;
		keep(v);
		return [copy, v];
	}

	function keep(v:T):Void {
		history.push(v);
	}
}

class Main {
	static function main():Void {
		var strings = new Store("a");
		strings.set("b");
		var pair = strings.twice("c");
		Sys.println(strings.value + " " + strings.history.join(",") + " " + pair.join(","));

		var ints = new Store(1);
		ints.set(2);
		Sys.println(ints.value + " " + ints.history.join(",") + " " + ints.twice(3).join(","));

		var items = new Store(new Item("x"));
		var y = new Item("y");
		items.set(y);
		y.name = "y2";
		Sys.println(items.value.name + " " + [for (item in items.history) item.name].join(","));

		var arrays = new Store([1]);
		arrays.set([2, 3]);
		Sys.println(arrays.value.length + " " + arrays.history.length + " " + arrays.twice([4]).length);
	}
}
