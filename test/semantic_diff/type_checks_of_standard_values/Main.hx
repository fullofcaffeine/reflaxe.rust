// `Std.isOfType` for untyped arrays, bytes, maps and other standard values (haxe_rust-yo5t).
import haxe.io.Bytes;
import haxe.ds.*;
class Main {
	static function kinds(d:Dynamic) { // dynamic-usage-guard: allow the test checks untyped values
		var out = [];
		if (Std.isOfType(d, Array)) out.push("Array");
		if (Std.isOfType(d, String)) out.push("String");
		if (Std.isOfType(d, StringMap)) out.push("StringMap");
		if (Std.isOfType(d, IntMap)) out.push("IntMap");
		if (Std.isOfType(d, haxe.Constraints.IMap)) out.push("IMap");
		if (Std.isOfType(d, Bytes)) out.push("Bytes");
		if (Std.isOfType(d, Date)) out.push("Date");
		if (Std.isOfType(d, List)) out.push("List");
		if (Std.isOfType(d, haxe.Exception)) out.push("Exception");
		if (Std.isOfType(d, Int)) out.push("Int");
		return out.join(",");
	}
	static function generic<T>(v:T) return Std.isOfType(v, Array);
	static function held(d:Dynamic, c:Class<Dynamic>) return Std.isOfType(d, c); // dynamic-usage-guard: allow the test checks untyped values
	static function main() {
		var all:Array<Dynamic> = // dynamic-usage-guard: allow the test checks untyped values
			 [[1], ["a"], [[1.5]], ([1, "x"] : Array<Any>), "s", ["a" => 1], [1 => 2], Bytes.ofString("x"), Date.now(), new List<Int>(), new haxe.Exception("e"), 5, null, {a: 1}, new StringMap<Int>()];
		for (d in all) Sys.println(kinds(d) + " " + held(d, Array) + " " + held(d, String));
		Sys.println(generic([1]));
		Sys.println(generic(1));
		Sys.println(generic(["q"]));
		var j:Dynamic = haxe.Json.parse('{"a":[1,2],"b":{"c":[]}}'); // dynamic-usage-guard: allow parsed JSON is untyped
		Sys.println(Std.isOfType(j.a, Array) + " " + Std.isOfType(j.b, Array) + " " + Std.isOfType(j.b.c, Array));
	}
}
