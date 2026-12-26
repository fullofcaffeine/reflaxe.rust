/** Constraints can declare one variable with different types: each reads and writes the object itself. **/
class Box<V> {
	public var value:V;

	public function new(value:V)
		this.value = value;
}

class Item {
	public var count:Int = 1;
	public var name:String = "item";

	public function new() {}

	public function size():Int
		return count * 2;
}

class Main {
	static function number<T:{var value:Int;}>(item:T):Int
		return ++item.value;

	static function text<T:{var value:String;}>(item:T):String
		return item.value + "!";

	static function count<T:{var count:Int;}>(item:T):Int
		return item.count += 5;

	static function maybeCount<T:{var count:Null<Int>; function size():Int;}>(item:T):String
		return (item.count == null ? "none" : "some " + item.count) + " " + item.size();

	static function name<T:{var name:String;}>(item:T):String
		return item.name;

	static function maybeName<T:{var name:Null<String>;}>(item:T):String
		return item.name == null ? "nobody" : "named " + item.name;

	static function main() {
		var box = new Box(41);
		Sys.println(number(box) + " " + box.value);
		Sys.println(text(new Box("w")));
		var item = new Item();
		Sys.println(count(item) + " " + maybeCount(item) + " " + item.count);
		Sys.println(name(item) + " " + maybeName(item));
	}
}
