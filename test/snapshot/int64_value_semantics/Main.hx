import haxe.Int64;

/**
	`haxe.Int64` is a native 64-bit integer value (haxe_rust-88cu): equal values are equal everywhere,
	also as `Dynamic` and inside arrays, and a Dynamic Int64 prints its number. This matches Haxe's C++,
	JVM, C# and HashLink targets; the interpreter and JS emulate Int64 with an object and differ.
**/
class Main {
	static function main() {
		var a = Int64.make(1, 2);
		var b = Int64.make(1, 2);
		var big = Int64.parseString("9223372036854775807");
		Sys.println("typed eq " + (a == b));
		var da:Dynamic = a; // dynamic-usage-guard: allow fixture for native Int64 value semantics through Dynamic
		var db:Dynamic = b; // dynamic-usage-guard: allow fixture for native Int64 value semantics through Dynamic
		Sys.println("dynamic eq " + (da == db));
		Sys.println("dynamic string " + Std.string(da));
		var xs = [a, Int64.ofInt(7), big];
		Sys.println("indexOf " + xs.indexOf(b) + " contains " + xs.contains(Int64.ofInt(7)));
		Sys.println("remove " + xs.remove(Int64.ofInt(7)) + " length " + xs.length);
		Sys.println("isInt64 " + Int64.isInt64(da) + " isOfType Int " + Std.isOfType(da, Int));
		Sys.println("wrap " + Std.string(big + Int64.ofInt(1)));
		Sys.println("compare sign " + (Int64.compare(a, big) < 0) + " " + (Int64.ucompare(Int64.ofInt(-1), big) > 0));
		var n:Null<Int64> = null;
		Sys.println("null " + (n == null));
		n = a;
		Sys.println("nullable " + Std.string(n));
		var anon:Dynamic = {v: a}; // dynamic-usage-guard: allow fixture for native Int64 value semantics through Dynamic
		Sys.println("anon field " + Std.string(anon.v) + " eq " + (anon.v == db));
		var vec = new haxe.ds.Vector<Int64>(2);
		vec[0] = big;
		Sys.println("vector " + vec.length + " " + Std.string(vec[0]) + " " + Std.string(vec[1]));
		var holes:Array<Int64> = [];
		holes[2] = a;
		Sys.println("holes " + holes.length + " " + Std.string(holes[0]));
		var bytes = haxe.io.Bytes.ofHex("0700000001000000");
		Sys.println("bytes " + Std.string(bytes.getInt64(0)) + " " + bytes.length);
		var nums = [Int64.ofInt(1), a];
		Sys.println("array string " + Std.string(nums));
		Sys.println("json " + haxe.Json.stringify({v: a, w: nums}));
		var five:Dynamic = Int64.ofInt(5); // dynamic-usage-guard: allow fixture for native Int64 value semantics through Dynamic
		var fiveInt:Dynamic = 5; // dynamic-usage-guard: allow fixture for native Int64 value semantics through Dynamic
		Sys.println("int64 vs int " + (five == fiveInt));
	}
}
