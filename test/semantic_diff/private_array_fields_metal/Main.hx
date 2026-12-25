class Item {
	public var name:String;

	public function new(name:String)
		this.name = name;
}

/** Every use keeps the array inside the object. **/
class Direct {
	final numbers:Array<Int> = [];
	final names:Array<String> = ["a", "b"];
	final items:Array<Item>;
	final maybe:Array<Null<Int>> = new Array();
	final empty:Array<Float> = new Array();
	var calls = 0;

	public function new(first:String) {
		items = [new Item(first), new Item("second")];
		numbers.push(items.length);
	}

	function next():Int {
		calls++;
		numbers.push(calls);
		return calls;
	}

	public function run():Void {
		// The argument changes the same array.
		Sys.println(numbers.push(next() * 10));
		Sys.println(numbers[next()]);
		numbers[next()] = next();
		numbers[numbers.length] = 7;
		numbers.unshift(numbers[0]);
		var total = 0;
		for (n in numbers)
			total += n;
		Sys.println(total + " of " + numbers.length);
		numbers.reverse();
		Sys.println(numbers.pop() + " " + numbers.shift() + " " + numbers.length);
		var i = 0;
		numbers[i++] = i * 100;
		numbers[i] = i++ + 40;
		var add = () -> numbers.push(numbers[0] + 1);
		add();
		Sys.println(numbers[0] + " " + numbers[1] + " " + numbers[2] + " " + numbers[numbers.length - 1]);
	}

	public function text():String {
		names.push(names[0] + names[1]);
		names[0] = "z";
		var out = "";
		for (i in 0...names.length)
			out += names[i] + ",";
		for (name in names)
			out += name.toUpperCase();
		return out;
	}

	public function objects():String {
		var kept = items[0];
		items[0] = new Item("new");
		kept.name += "!";
		items[1].name = "changed";
		var out = kept.name;
		for (item in items)
			out += " " + item.name;
		return out;
	}

	public function gaps():String {
		maybe[2] = 5;
		var last = maybe.pop();
		return maybe.length + " " + maybe[0] + " " + last + " " + maybe.pop() + " " + maybe.shift() + " " + maybe.shift() + " " + maybe.pop();
	}

	public function floats():String {
		empty[0] = 0.5; empty[1] = 1.5;
		empty.push(empty[1] * 2);
		return empty.length + " " + empty.shift() + " " + empty[1];
	}

	public function growing():Int {
		var seen = 0;
		for (n in numbers) {
			seen++;
			if (seen < 4)
				numbers.push(n);
		}
		return seen;
	}

	public function moveTo(other:Direct):String {
		other.numbers.push(numbers[0]);
		numbers[0] = other.numbers[other.numbers.length - 1] + other.numbers.length;
		return numbers[0] + " " + other.numbers.length;
	}
}

/** Each use needs an array that other code can also hold. **/
class Shared {
	final given:Array<Int> = [];
	final kept:Array<Int> = [];
	final inlined:Array<Int> = [];
	final counted:Array<Int> = [1, 2];
	var replaced:Array<Int> = [];

	public function new() {}

	public function give():Array<Int>
		return given;

	public function fill():Void {
		given.push(1);
		replaced.push(2);
		replaced = [8, 9];
		var other = kept;
		other.push(3);
		counted[0] += 5;
		counted[1]++;
	}

	/** Haxe copies this body, and with it the field access, into the caller. **/
	public inline function addInlined(value:Int):Int
		return inlined.push(value);

	public function show():String
		return given.length + " " + kept.length + " " + inlined.length + " " + replaced.length + " " + counted[0] + " " + counted[1];
}

class Base {
	final parts:Array<String> = [];

	public function new() {}

	public function add(part:String):Void
		parts.push(part);
}

class Child extends Base {
	public function count():Int
		return parts.length;
}

class Main {
	static function main() {
		var direct = new Direct("first");
		direct.run();
		Sys.println(direct.text());
		Sys.println(direct.objects());
		Sys.println(direct.gaps());
		Sys.println(direct.floats());
		Sys.println(direct.growing());
		Sys.println(direct.moveTo(new Direct("x")));
		Sys.println(direct.moveTo(direct));
		var shared = new Shared();
		var list = shared.give();
		shared.fill();
		list.push(5);
		shared.addInlined(1);
		Sys.println(shared.addInlined(2));
		Sys.println(shared.show());
		var child = new Child();
		child.add("p");
		Sys.println(child.count());
	}
}
