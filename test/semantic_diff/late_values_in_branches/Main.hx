interface Named { function name():String; }
class Dog implements Named { public function new() {} public function name() return "dog"; }
class Main {
	static function gen<T>(a:T, b:T, c:Bool):T { var r:T; var f = () -> { if (c) r = a else r = b; }; f(); f(); return r; }
	static function branch(c:Bool):Int { var x:Int; if (c) { x = 1; return x; } else { var f = () -> x; x = 2; return f() + x; } }
	static function pick(n:Int):String { var s:String; switch n { case 0: s = "zero"; case _: var f = () -> s + "?"; s = "more"; return f(); } return s; }
	static function both(c:Bool):String { var s:String; if (c) s = "yes" else s = "no"; var f = () -> s + "!"; return f(); }
	static function main() {
		Sys.println(gen("a", "b", false) + gen(1, 2, true));
		Sys.println(branch(true) + branch(false));
		Sys.println(pick(0) + pick(3) + both(true) + both(false));
		var pet:Named; var call = () -> pet.name(); pet = new Dog(); Sys.println(call());
	}
}
