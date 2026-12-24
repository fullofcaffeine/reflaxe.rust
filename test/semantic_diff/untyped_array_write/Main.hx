// Writing elements through an untyped value (haxe_rust-p906.7).
class Main {
	static function dyn(x:Dynamic):Dynamic return x; // dynamic-usage-guard: allow the test writes elements through an untyped value
	static function key():Int { Sys.println("index"); return 0; }
	static function value():String { Sys.println("value"); return "v"; }
	static function main() {
		var ints = [10, 20]; var a:Dynamic = dyn(ints); // dynamic-usage-guard: allow the test writes elements through an untyped value
		a[1] = 5; Sys.println(ints[1] + a.length); a[2] = 7; Sys.println(ints.length + ints[2]);
		var floats = [1.5]; var f:Dynamic = floats; f[0] = 2; f[1] = 2.5; Sys.println(floats[0] / 4 + floats[1]); // dynamic-usage-guard: allow the test writes elements through an untyped value
		var texts = ["a"]; var t:Dynamic = texts; t[0] = "b"; t[1] = null; Sys.println(texts[0] + texts[1]); // dynamic-usage-guard: allow the test writes elements through an untyped value
		var flags = [true]; var b:Dynamic = flags; b[0] = false; Sys.println(flags[0]); // dynamic-usage-guard: allow the test writes elements through an untyped value
		var mixed:Array<Dynamic> = [1, "x"]; var m:Dynamic = mixed; m[0] = "one"; m[1] = 1.5; Sys.println(mixed[0] + mixed[1]); // dynamic-usage-guard: allow the test writes elements through an untyped value
		var at:Dynamic = 1; ints[0] = 3; a[at] = ints[0]; Sys.println(ints[1]); var r:Int = a[0] = 9; Sys.println(r + ints[0]); // dynamic-usage-guard: allow the test writes elements through an untyped value
		t[key()] = value(); Sys.println(texts[0]);
	}
}
