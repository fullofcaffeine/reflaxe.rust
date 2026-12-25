class Main {
	static var total = -2147483648;
	var field = -2147483648;
	function new() {}
	static function mod(a:Int, b:Int):Int return a % b;
	static function modu(a:Int, b:Int):Int { a %= b; return a; }
	static function modf(a:Float, b:Float):Float { a %= b; return a; }
	static function main() {
		var min = -2147483648;
		Sys.println(mod(7, 3) + " " + mod(-7, 3) + " " + mod(7, -3));
		Sys.println(mod(min, -1) + " " + modu(min, -1) + " " + modu(-9, 4));
		var one = -1;
		Sys.println(min % -1);
		min %= -1;
		Sys.println(min);
		var n = 10; n %= 4; Sys.println(n);
		Sys.println(modf(7.5, 2) + " " + modf(-7.5, one) + " " + 7.5 % 2);
		total %= one; Sys.println(total);
		var m = new Main(); m.field %= one; Sys.println(m.field);
		var a = [-2147483648, 9]; a[0] %= one; a[1] %= 5; Sys.println(a.join(","));
		var maybe:Null<Int> = -2147483648; maybe %= one; Sys.println(maybe);
		var big = haxe.Int64.make(0x80000000, 0); Sys.println(haxe.Int64.toStr(big % haxe.Int64.ofInt(-1)));
		var items = [1, 2, 3]; Sys.println(7 % items.length);
	}
}
