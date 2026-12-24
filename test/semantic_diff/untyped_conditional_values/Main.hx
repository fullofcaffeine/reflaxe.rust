/** Haxe types these conditionals, casts and functions as untyped; each branch keeps its own value. **/
class Main {
	static function guarded(e:Void->Dynamic):Void->Dynamic { // dynamic-usage-guard: allow the test formats untyped values
		return function() {
			try {
				return e();
			} catch (error:Dynamic) { // dynamic-usage-guard: allow the test formats untyped values
				throw "Error: " + Std.string(error);
			}
		}
	}

	static function operation(op:String, a:Dynamic, b:Dynamic):Void->Dynamic { // dynamic-usage-guard: allow the test formats untyped values
		return switch (op) {
			case "+": function() return cast a() + b();
			case ">": function() return cast a() > b();
			case "&&": function() return cast a() && b();
			default: throw "no " + op;
		}
	}

	static function main() {
		for (hour in [0, 7]) {
			Sys.println(Std.string(hour == 0 ? 12 : hour) + "|" + (hour == 0 ? 12 : hour));
			Sys.println(Std.string(switch (hour) { case 0: "zero"; case _: "other"; }));
			Sys.println(Std.string(hour == 0 ? [1, 2] : [hour]));
		}
		Sys.println(guarded(() -> 5)());
		try guarded(() -> throw "stop")() catch (error:String) Sys.println(error);
		Sys.println(operation("+", () -> 1, () -> 2)());
		Sys.println(operation(">", () -> 1, () -> 2)());
		Sys.println(operation("&&", () -> true, () -> true)());
		var date = new Date(2024, 0, 5, 3, 4, 9);
		Sys.println(DateTools.format(date, "%Y-%m-%d %H:%M:%S|%e|%k|%I|%p|%F|%T"));
	}
}
