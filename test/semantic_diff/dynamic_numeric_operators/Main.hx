/**
	Arithmetic, comparisons, updates, and Std.int with Dynamic operands, as code that handles parsed
	JSON writes them (haxe_rust-xex1, haxe_rust-d61q). Each used to emit Rust that did not compile.
	Dynamic locals are used several times, in loops, and in closures, because the generated Rust must
	not move them.
**/
class Counter {
	public var value:Dynamic = 1; // dynamic-usage-guard: allow fixture for Dynamic numeric operators

	public function new() {}

	public function bump():Dynamic { // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		value += 2;
		return value++;
	}
}

class Main {
	static function caught(label:String, run:() -> Void):Void {
		try {
			run();
			Sys.println(label + " no error");
		} catch (e:Dynamic) { // dynamic-usage-guard: allow fixture for Dynamic numeric operators
			Sys.println(label + " caught");
		}
	}

	static function main() {
		var list:Array<Dynamic> = haxe.Json.parse('[1, 2.5, 4]'); // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var total = 0.0;
		for (item in list)
			total += item;
		Sys.println("sum " + total);
		var data:Dynamic = haxe.Json.parse('{"price": 12.75, "qty": 3, "neg": -2.5, "name": "tea", "flags": 6}'); // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var cost:Float = data.price * data.qty;
		Sys.println("cost " + cost);
		var count:Int = 10;
		var more:Float = count + data.price;
		var fewer:Float = data.price + count;
		var diff:Float = 100 - data.price;
		var ratio:Float = data.price / 5;
		Sys.println("mixed " + more + " " + fewer + " " + diff + " " + ratio);
		Sys.println("cmp " + (data.qty > 2) + " " + (data.price <= 12.75) + " " + (1.5 < data.qty) + " " + (data.qty >= count));
		var acc = 1.0;
		acc *= data.qty;
		acc -= data.price;
		acc += data.qty;
		Sys.println("acc " + acc);
		var ints:Dynamic = data.qty + 4; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var label:Dynamic = data.name + 2; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var both:Dynamic = data.qty + data.price; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		Sys.println("add " + ints + " " + (ints == 7) + " " + label + " " + both);
		Sys.println("int " + Std.int(data.price) + " " + Std.int(data.qty) + " " + Std.int(data.neg));

		// A Dynamic local read by several operators, in loops, and in a closure.
		var di:Dynamic = 3; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var df:Dynamic = 2.5; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var ds:Dynamic = "s"; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var dn:Dynamic = null; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		Sys.println("local " + (di > 2) + " " + (di > 1) + " " + (Std.int(df) + Std.int(df)));
		var x:Float = di - 1;
		var y:Float = di * 2;
		Sys.println("local arith " + x + " " + y + " " + (di % 2) + " " + (df / 2));
		var loop = 0.0;
		for (i in 0...3) {
			if (di > i)
				loop += di;
			loop *= df;
		}
		Sys.println("loop " + loop);
		var steps = 0;
		while (steps < di)
			steps++;
		Sys.println("while " + steps);
		var check = () -> Std.string(di > 2) + " " + Std.string(df - 1);
		Sys.println("closure " + check());

		// Two Dynamic values, Dynamic and String, Dynamic and Null<Int>, and null.
		var nn:Null<Int> = 2;
		Sys.println("order " + (di < df) + " " + (df < di) + " " + (di >= di) + " " + (ds < "t") + " " + ("a" < ds) + " " + (di > nn));
		Sys.println("no order " + (dn < 1) + " " + (dn >= 1) + " " + (1 < dn) + " " + (ds < 1) + " " + (data.missing > 1));
		var sorted:Array<Dynamic> = haxe.Json.parse('[3, 1.5, 2, -1]'); // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		sorted.sort((a:Dynamic, b:Dynamic) -> a < b ? -1 : (a > b ? 1 : 0)); // dynamic-usage-guard: allow fixture sorts parsed JSON values
		Sys.println("sorted " + sorted);
		var nullable:Dynamic = di + nn; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		Sys.println("null int " + nullable);

		// Updates of a Dynamic target.
		var d:Dynamic = 5; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		d += 1;
		Sys.println("d " + d);
		d += 1.5;
		d -= 1;
		d *= di;
		Sys.println("d " + d);
		var e:Dynamic = 6; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var old = e++;
		++e;
		Sys.println("inc " + old + " " + e + " " + (-e) + " " + (e--) + " " + e);
		var text:Dynamic = "n"; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		text += 1;
		text += "x";
		Sys.println("text " + text);
		var counter = new Counter();
		Sys.println("field " + counter.bump() + " " + counter.value);
		var cells:Array<Dynamic> = [1, 2.5]; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		cells[0] += 1;
		cells[1] *= 2;
		Sys.println("cells " + cells);
		var prices:Map<String, Float> = ["a" => 1.5];
		prices["a"] += df;
		Sys.println("map " + prices["a"]);

		// An Int payload stays an Int through updates, so counter loops end and compare equal.
		var left:Dynamic = 3; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		while (left != 0)
			left -= 1;
		var down:Dynamic = 3; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		down -= 1;
		var asInt:Int = down;
		Sys.println("counter " + left + " " + (down == 2) + " " + asInt + " " + Std.isOfType(down, Int));
		switch (down) {
			case 2:
				Sys.println("two");
			default:
				Sys.println("other");
		}
		var q:Dynamic = 7; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		q *= 2;
		q %= 4;
		var half:Dynamic = 6; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		half /= 4;
		Sys.println("int ops " + q + " " + Std.isOfType(q, Int) + " " + half);
		var tally:Dynamic = 0; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		tally++;
		tally++;
		tally--;
		var shared:Dynamic = 0; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var bump = function():Void {
			shared++;
		};
		bump();
		shared++;
		var keep:Dynamic = 5; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var before:Dynamic = keep--; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		Sys.println("statement inc " + tally + " " + shared + " " + before);
		var w:Dynamic = 2; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var reads:Dynamic = w + (w += 5); // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		Sys.println("reads " + reads + " " + w);

		// Equality and order of Dynamic values that are not numbers.
		var obj:Dynamic = counter; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var yes:Dynamic = true; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var no:Dynamic = false; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		Sys.println("equal order " + (dn >= dn) + " " + (dn <= dn) + " " + (obj <= obj) + " " + (yes > no) + " " + (no < yes) + " " + (yes >= yes));
		Sys.println("numeric eq " + (di == 3.0) + " " + (df == 2.5) + " " + (di != 3.5) + " " + (~di));

		// Int operators on Dynamic values, and payloads that are not numbers.
		Sys.println("bits " + (di & 1) + " " + (di << 1) + " " + (di | di) + " " + (data.flags & 2));
		var arr:Array<Dynamic> = [1, 2.5, "x"]; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		var joined:Dynamic = ds + arr; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		Sys.println("joined " + joined);
		caught("bool add", () -> {
			var flag = true;
			var r:Dynamic = di + flag; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
			Sys.println(r);
		});
		caught("string sub", () -> {
			var r:Float = ds - 1;
			Sys.println(r);
		});
		caught("string dec", () -> {
			var word:Dynamic = "s"; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
			word--;
			Sys.println(word);
		});
		var lowest:Dynamic = -2147483648; // dynamic-usage-guard: allow fixture for Dynamic numeric operators
		lowest %= -1;
		Sys.println("min rem " + lowest + " " + Std.isOfType(lowest, Int));
		caught("null mult", () -> {
			var r:Float = dn * 2;
			Sys.println(r);
		});
	}
}
