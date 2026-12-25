/** The arguments of `o.items.push(...)` can give `o` another object: Haxe finds the object first. **/
class Box {
	var items:Array<Int>;

	public function new() {
		items = [];
	}

	public function dump():String {
		var s = "[";
		for (i in 0...items.length)
			s += items[i] + ",";
		return s + "]";
	}

	public static function order(a:Box, b:Box):Void {
		var o = a;
		o.items.push({
			o = b;
			7;
		});
		Sys.println(a.dump() + " " + b.dump());
		var p = a;
		p.items[{
			p = b;
			0;
		}] = 99;
		Sys.println(a.dump() + " " + b.dump());
		var q = a;
		q.items[0] = {
			q = b;
			5;
		};
		Sys.println(a.dump() + " " + b.dump());
		var r = a;
		function sw():Int {
			r = b;
			return 1;
		}
		r.items.push(sw());
		Sys.println(a.dump() + " " + b.dump());
		r = a;
		Sys.println(r.items[sw() - 1]);
		r = a;
		r.items[sw()] = 77;
		Sys.println(a.dump() + " " + b.dump());
		r = a;
		r.items.unshift(sw() + 10);
		Sys.println(a.dump() + " " + b.dump());
	}
}

class Kept {
	var items:Array<Int> = [];

	public function new(given:Array<Int>)
		for (item in given)
			items.push(item);

	/** Its loop sees the elements that the loop itself adds and removes. **/
	public function grow():String {
		var seen = "";
		for (item in items) {
			seen += item + ";";
			if (items.length < 6)
				items.push(item * 2);
			if (item == 8)
				items.pop();
		}
		for (left in items)
			for (right in items)
				if (left < right)
					seen += left + "<" + right + " ";
		return seen;
	}
}

class Named {
	var items:Array<Int> = [];

	public function new(given:Array<Int>)
		for (item in given)
			items.push(item);

	/** An untyped second name shares the array. **/
	public function untypedName():String {
		var other:Dynamic = items; // dynamic-usage-guard: allow the test reads the array through an untyped name
		return other[0] + " " + other.length;
	}
}

class Main {
	static function main() {
		Box.order(new Box(), new Box());
		var one = new Kept([1, 2, 3]);
		Sys.println(one.grow());
		Sys.println(new Named([10, 20]).untypedName());
	}
}
