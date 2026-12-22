enum Tag {
	Text(value:String);
	Num(value:Int);
}

class Holder {
	public var run:Int->Int;

	public function new(run:Int->Int)
		this.run = run;

	public function twice(n:Int):Int
		return run(run(n));

	public function pick(own:Bool):Int->Int
		return own ? twice : run;
}

class Cell<T> {
	public var value:T;

	public function new(value:T)
		this.value = value;
}

class Started {
	public var first:Int->Int = Started.triple;
	public var second:Int->Int;
	public var anything:Dynamic = Started.triple; // dynamic-usage-guard: allow the test stores functions as untyped values

	public function new()
		second = triple;

	public static function triple(n:Int):Int
		return n * 3;

	public static dynamic function change(n:Int):Int
		return n + 100;
}

/** Function values chosen by a branch, in every place that takes one (haxe_rust-og2h, haxe_rust-e4gu). **/
class Main {
	static var stored:Int->Int = add;

	static function add(n:Int):Int
		return n + 1;

	static function apply(f:Int->Int, n:Int):Int
		return f(n);

	static function arms(count:Int, tag:String, items:Array<Int>):String {
		var pick = switch (count) {
			case 1: () -> "one";
			case 2: () -> "two " + tag;
			default: () -> "many " + items.length;
		};
		return pick() + pick();
	}

	static function byName(name:String):Int->Int
		return switch (name) {
			case "add": add;
			case "stored": stored;
			case "double": n -> n * 2;
			default: null;
		};

	static function unknown(flag:Bool, value:Dynamic):Int { // dynamic-usage-guard: allow the test reads functions back from untyped values
		var chosen:Int->Int = flag ? value : add;
		var both:Int->Int = flag ? value : value;
		var maybe:Null<Int->Int> = flag ? value : null;
		return chosen(1) * 100 + both(2) * 10 + (maybe == null ? 0 : maybe(3));
	}

	static function main():Void {
		for (count in 1...4)
			Sys.println(arms(count, "t", [1, 2]));
		for (name in ["add", "stored", "double", "none"]) {
			var f = byName(name);
			Sys.println(f == null ? "null" : "" + f(10));
		}
		Sys.println(unknown(true, (n:Int) -> n + 5));
		Sys.println(unknown(false, (n:Int) -> n + 5));

		var on = add(0) == 1;
		var chosen = on ? add : stored;
		Sys.println(chosen(1));
		var local = if (on) add else n -> n;
		Sys.println(local(2));
		Sys.println(apply(on ? add : n -> n, 3));
		Sys.println(apply(stored, 4));
		var copy = stored;
		Sys.println(copy(5));
		var holder = new Holder(on ? add : stored);
		Sys.println(holder.pick(true)(6) + holder.pick(false)(6));
		holder.run = on ? n -> n * 3 : add;
		Sys.println(holder.pick(true)(6));
		stored = on ? n -> n - 1 : add;
		Sys.println(stored(7));
		var list = [add, stored, on ? add : stored];
		var sum = 0;
		for (f in list)
			sum += f(8);
		Sys.println(sum);
		var record = {run: on ? add : stored, other: add};
		Sys.println(record.run(9) + record.other(9));
		var make = on ? Text : Text;
		Sys.println(make("made"));
		var guarded = try (on ? add : stored) catch (e:haxe.Exception) stored;
		Sys.println(guarded(11));
		var fallback:Null<Int->Int> = on ? null : add;
		var used = fallback != null ? fallback : add;
		Sys.println(used(12));
		Sys.println(apply(Started.change, 1));
		var changing:Int->Int = Started.change;
		Sys.println(changing(2));
		var started = new Started();
		Sys.println(started.first(2) + started.second(3));
		var cell = new Cell<Int->Int>(add);
		Sys.println(cell.value(1));
		cell.value = Started.triple;
		Sys.println(cell.value(2));
		var anything:Dynamic = add; // dynamic-usage-guard: allow the test reads functions back from untyped values
		var back:Int->Int = anything;
		Sys.println(back(3));
		var steps = 0;
		var ending:Int->Int = {
			steps++;
			Started.triple;
		};
		Sys.println(ending(4));
		var chosen:Int->Int = if (steps == 1) {
			steps++;
			Started.triple;
		} else add;
		Sys.println(chosen(5));
		var tried:Int->Int = try {
			steps++;
			Started.triple;
		} catch (e:haxe.Exception) add;
		Sys.println(tried(6) + steps);
		var fromField:Int->Int = started.anything;
		Sys.println(fromField(5));
		var root:Float->Float = Math.sqrt;
		Sys.println(root(9) + 0.5);
		var rootOrNot:Float->Float = steps == 3 ? Math.sqrt : n -> n;
		Sys.println(rootOrNot(16) + 0.5);
		var byName:Map<String, Dynamic> = ["add" => add]; // dynamic-usage-guard: allow the test stores functions as untyped values
		byName.set("triple", Started.triple);
		var fromMap:Int->Int = byName.get("add");
		var fromSet:Int->Int = byName.get("triple");
		Sys.println(fromMap(6) + fromSet(6));
		var typed:{f:Int->Int, ?g:Int->Int} = {f: add};
		typed.g = Started.triple;
		Sys.println(typed.f(4) + typed.g(4));
		var block = {
			var extra = 5;
			n -> n + extra;
		};
		Sys.println(block(13));
	}
}
