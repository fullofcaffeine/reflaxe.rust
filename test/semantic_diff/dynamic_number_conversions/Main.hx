/**
	A Dynamic number converts to `Float` whether it holds an `Int` or a `Float`, and a Dynamic null
	converts to `null` for a `Null<T>` destination, as on other Haxe targets.

	- haxe_rust-oqom: a Dynamic holding an `Int` (such as a `Json.parse` integer) panicked when
	  converted to `Float`.
	- haxe_rust-bfbp: a Dynamic null assigned to `Null<T>` threw Null Access instead of becoming null.
**/
class Holder {
	public var value:Null<Float>;
	public var count:Null<Int> = 1;
	public var total:Float = 0;

	public function new() {}
}

class Main {
	static function half(v:Float):Float {
		return v / 2;
	}

	static function describe(v:Null<Float>):String {
		return v == null ? "null" : "v" + v;
	}

	static function pick(data:Dynamic, key:String):Null<Int> { // dynamic-usage-guard: allow fixture for Dynamic to Float and Null<T> conversions
		return Reflect.field(data, key);
	}

	static function main() {
		var boxed:Dynamic = 16; // dynamic-usage-guard: allow fixture for Dynamic to Float and Null<T> conversions
		var f:Float = boxed;
		Sys.println(f * 2);
		Sys.println(Math.sqrt(boxed));

		var data:Dynamic = haxe.Json.parse('{"n": 3, "x": 2.5, "list": [1, 2.5]}'); // dynamic-usage-guard: allow fixture for Dynamic to Float and Null<T> conversions
		var n:Float = data.n;
		var x:Float = data.x;
		Sys.println(n + x);
		Sys.println(half(data.n));
		var list:Array<Dynamic> = data.list; // dynamic-usage-guard: allow fixture for Dynamic to Float and Null<T> conversions
		var total = 0.0;
		for (item in list) {
			var v:Float = item;
			total += v;
		}
		Sys.println(total);
		var i:Int = data.n;
		Sys.println(i + 1);

		var nullableInt:Null<Int> = 5;
		var fromNullable:Dynamic = nullableInt; // dynamic-usage-guard: allow fixture for Dynamic to Float and Null<T> conversions
		var widened:Float = fromNullable;
		Sys.println(widened);

		// Null<T> destinations: locals, arguments, fields, returns, and array elements.
		var nothing:Null<Float> = data.missing;
		var some:Null<Float> = data.n;
		var noInt:Null<Int> = data.missing;
		var noBool:Null<Bool> = data.missing;
		Sys.println((nothing == null) + " " + some + " " + (noInt == null) + " " + (noBool == null));
		Sys.println(describe(data.missing) + " " + describe(data.n) + " " + describe(data.x));
		var holder = new Holder();
		holder.value = data.missing;
		holder.count = data.missing;
		Sys.println((holder.value == null) + " " + (holder.count == null));
		holder.value = data.n;
		holder.count = data.n;
		Sys.println(holder.value + " " + holder.count);
		Sys.println((pick(data, "missing") == null) + " " + pick(data, "n"));
		var scores:Array<Null<Float>> = [data.missing, data.n];
		Sys.println((scores[0] == null) + " " + scores[1]);

		var text:Dynamic = "abc"; // dynamic-usage-guard: allow fixture for Dynamic to Float and Null<T> conversions
		var code:Null<Int> = text.charCodeAt(9);
		Sys.println(code == null);

		// A Dynamic local passed to a Null<Float> parameter more than once.
		var reused:Dynamic = data.n; // dynamic-usage-guard: allow fixture for Dynamic to Float and Null<T> conversions
		Sys.println(describe(reused) + " " + describe(reused));

		// Casts, maps, and Reflect.setField.
		var castNumber:Null<Float> = cast boxed;
		var checked = (boxed : Null<Float>);
		var table = new Map<String, Null<Float>>();
		table.set("b", boxed);
		Sys.println(castNumber + " " + checked + " " + table.get("b"));
		Reflect.setField(holder, "total", data.n);
		Sys.println(holder.total);

		// Null<Dynamic> sources: DynamicAccess.get and a nullable Dynamic local.
		var access:haxe.DynamicAccess<Dynamic> = haxe.Json.parse('{"n": 3}'); // dynamic-usage-guard: allow fixture for Dynamic to Float and Null<T> conversions
		var got:Null<Float> = access.get("n");
		var gone:Null<Float> = access.get("zz");
		var maybe:Null<Dynamic> = 16; // dynamic-usage-guard: allow fixture for Dynamic to Float and Null<T> conversions
		var fromMaybe:Null<Float> = maybe;
		holder.value = maybe;
		Sys.println(got + " " + (gone == null) + " " + fromMaybe + " " + holder.value);
	}
}
