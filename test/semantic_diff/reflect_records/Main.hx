// Reflect functions that read, copy and change records and objects.
enum E { A; B(x:Int); }
class P { public var w = 4; public function new() {} public function m() {} }
class Q extends P { public var extra = "x"; }
class Main { static function main() {
	var p = new P(); var q:P = new Q();
	var vs:Array<Dynamic> = [null, 1, 1.5, true, "s", [1], {a: 1}, p, A, B(1)]; // dynamic-usage-guard: allow the test holds values of any type
	for (v in vs) Sys.println(Reflect.isEnumValue(v));
	var o:Dynamic = {a: 1, b: "x"}; var c:Dynamic = Reflect.copy(o); Reflect.setField(c, "a", 5); Sys.println(o.a + " " + c.a + " " + Reflect.copy(null)); // dynamic-usage-guard: allow the test holds values of any type
	var typed = {n: 1}; var twin = Reflect.copy(typed); twin.n = 2; Sys.println(typed.n + twin.n);
	Sys.println(Reflect.deleteField(o, "a") + " " + Reflect.deleteField(o, "a") + " " + Reflect.hasField(o, "a"));
	Sys.println(Reflect.hasField(p, "m") + " " + Reflect.hasField(p, "w") + " " + Reflect.hasField(q, "extra") + " " + Reflect.hasField(p, "extra"));
	Reflect.setField(q, "w", 9); Reflect.setField(q, "extra", "y"); Sys.println(q.w + " " + Reflect.field(q, "extra") + " " + (cast q : Q).extra);
	var keep = [1, 2, 3].filter(Reflect.isEnumValue); Sys.println(keep.length);
} }
