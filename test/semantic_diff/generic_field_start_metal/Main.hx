/** A generic class may do other work before it assigns a field of its type parameter (haxe_rust-7okb). **/
class Box<T> {
	public var held:T;
	public var spare:T;
	public var log:String = "";

	public function new(value:T, other:T, swap:Bool) {
		if (swap) {
			var kept = value;
			value = other;
			other = kept;
		}
		log += "made";
		held = value;
		spare = other;
	}
}

class Pair<A, B> {
	public var left:A;
	public var right:B;

	public function new(b:B, a:A) {
		Sys.println("pair");
		try {
			left = a;
		} catch (e:String) {
			left = a;
		}
		right = b;
	}
}

class Child<T> extends Box<T> {
	public var extra:T;

	public function new(value:T) {
		super(value, value, false);
		Sys.println("child");
		extra = held;
	}
}

class TextChild extends Box<String> {
	public function new(text:String) {
		var longer = text + "!";
		super(longer, text, true);
	}
}

class Item {
	public var name:String;

	public function new(name:String) {
		this.name = name;
	}
}

class Main {
	static function main():Void {
		var text = new Box("a", "b", true);
		Sys.println(text.held + text.spare + text.log);
		var number = new Box(1, 2, false);
		Sys.println(number.held + number.spare);
		var item = new Item("one");
		var items = new Box(item, new Item("two"), false);
		items.held.name = "changed";
		Sys.println(item.name + items.spare.name + (items.held == item));
		var pair = new Pair(2.5, "left");
		Sys.println(pair.left + pair.right);
		var child = new Child([1, 2]);
		child.extra.push(3);
		Sys.println(child.held.length + child.spare.length);
		var closed = new TextChild("t");
		Sys.println(closed.held + closed.spare);
	}
}
