import haxe.ds.Option;

enum Result<T, E> {
	Done(value:T);
	Failed(reason:E, code:Int);
}

typedef Slot = {
	var held:Option<Dynamic>; // dynamic-usage-guard: allow the test stores typed enum values as untyped ones
	var count:Int;
}

/** A map, a record and an object hold `Option<Dynamic>` and receive values that already have a type. **/
class Main {
	static function show(option:Option<Dynamic>):String { // dynamic-usage-guard: allow the test reads untyped enum values
		return switch option {
			case Some(value): "some " + Std.string(value);
			case None: "none";
		}
	}

	static function result(found:Result<Dynamic, Dynamic>):String { // dynamic-usage-guard: allow the test reads untyped enum values
		return switch found {
			case Done(value): "done " + Std.string(value);
			case Failed(reason, code): "failed " + Std.string(reason) + " " + code;
		}
	}

	static function find(key:Int):Option<String>
		return key > 1 ? Some("found " + key) : None;

	static function main() {
		var number = Some(3);
		var nothing:Option<Int> = None;
		var named:Map<String, Option<Dynamic>> = ["a" => number, "b" => nothing, "c" => Some("text")]; // dynamic-usage-guard: allow the test stores untyped enum values
		Sys.println(show(named["a"]) + ", " + show(named["b"]) + ", " + show(named["c"]));

		var counted:Map<Int, Option<Dynamic>> = []; // dynamic-usage-guard: allow the test stores untyped enum values
		counted.set(1, number);
		counted[2] = number;
		for (key in 3...5)
			counted[key] = find(key - 2);
		Sys.println([for (key in 1...5) show(counted[key])].join(", "));

		var slot:Slot = {held: number, count: 1};
		var checked = ({held: number, count: 2} : Slot);
		Sys.println(show(slot.held) + slot.count + ", " + show(checked.held) + checked.count);
		slot.held = nothing;
		checked.held = find(9);
		Sys.println(show(slot.held) + ", " + show(checked.held));

		var failed:Result<Int, String> = Failed("late", 4);
		var done:Result<Bool, String> = Done(true);
		var results:Map<String, Result<Dynamic, Dynamic>> = ["x" => failed, "y" => done]; // dynamic-usage-guard: allow the test stores untyped enum values
		results["z"] = failed;
		Sys.println([for (key in ["x", "y", "z"]) result(results[key])].join(", "));

		// The typed values are still usable.
		Sys.println(switch number {
			case Some(value): value + 1;
			case None: 0;
		});
		Sys.println(show(number) + " " + result(failed));
	}
}
