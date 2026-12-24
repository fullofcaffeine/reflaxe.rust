enum Key {
	Small(n:Int);
	Big;
}

class Id {
	public function new() {}
}

class Slot<T> {
	var held:Array<T> = [];

	public function new() {}

	public function add(value:T):Void
		held.push(value);

	public function at(index:Int):Null<T>
		return index < held.length ? held[index] : null;
}

/** A nullable number kept in a generic container: a stored null reads back as null (haxe_rust-m4yf). **/
class Main {
	static function first<T>(values:Array<T>):Null<T>
		return values.length > 0 ? values[0] : null;

	static function show(label:String, value:Null<Int>):Void
		Sys.println(label + " " + (value == null) + " " + value);

	static function main():Void {
		var names = new Map<String, Null<Int>>();
		names.set("none", null);
		names.set("two", 2);
		Sys.println(names.get("none") == null);
		var none = names.get("none");
		show("string none", none);
		show("string two", names.get("two"));
		show("string missing", names["other"]);
		Sys.println(names.exists("none") + " " + names.exists("other"));
		var two:Null<Int> = names["two"];
		if (two != null)
			Sys.println(two + 1);

		var numbers = new Map<Int, Null<Float>>();
		numbers.set(1, null);
		numbers.set(2, 0.5);
		Sys.println(numbers.get(1) == null);
		Sys.println(numbers.get(2));
		var id = new Id();
		var objects = new Map<Id, Null<Bool>>();
		objects.set(id, null);
		Sys.println(objects.get(id) == null);
		objects.set(id, false);
		Sys.println(objects.get(id));
		var keys = new Map<Key, Null<Int>>();
		keys.set(Small(1), null);
		keys.set(Big, 9);
		show("enum none", keys.get(Small(1)));
		show("enum big", keys.get(Big));

		var total = 0;
		for (name => value in names)
			total += value == null ? 100 : value;
		Sys.println(total);

		var stack:Array<Null<Int>> = [null, 5, null];
		show("pop", stack.pop());
		show("shift", stack.shift());
		show("pop", stack.pop());
		show("empty", stack.pop());


		var slot = new Slot<Null<Int>>();
		slot.add(null);
		slot.add(4);
		show("slot none", slot.at(0));
		show("slot four", slot.at(1));
		show("slot outside", slot.at(2));

		var values:Array<Null<Int>> = [null, 1];
		show("function none", first(values));
		var held = first([(6 : Null<Int>)]);
		show("function six", held);

		var texts = new Map<String, Null<String>>();
		texts.set("none", null);
		texts.set("a", "A");
		Sys.println(texts.get("none") == null);
		Sys.println(texts.get("a"));
	}
}
