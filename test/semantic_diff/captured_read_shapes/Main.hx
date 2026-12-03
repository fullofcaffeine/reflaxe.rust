/**
	A local that a closure captures and reassigns lives in a shared cell. Each read must release the
	cell before a later part of the same expression writes it, or the program hangs (haxe_rust-lqbc).
	Every right side here writes the variable the left side read.
**/
class Box {
	public var x:Int;

	public function new(x:Int) {
		this.x = x;
	}

	public function plus(n:Int):Int {
		return x + n;
	}
}

class Main {
	static function pair(a:Int, b:Int):Int {
		return a * 10 + b;
	}

	static function pairS(a:String, b:String):String {
		return a + "|" + b;
	}

	static function operators():Void {
		var n = 6;
		function rhs():Int {
			n = 2;
			return 3;
		}
		var out = [n - rhs(), n * rhs(), n % rhs(), n << rhs(), n >> rhs(), n & rhs(), n | rhs(), n ^ rhs()];
		n = 6;
		var cmp = [n < rhs(), n <= rhs(), n > rhs(), n >= rhs(), n == rhs(), n != rhs()];
		n = 6;
		var neg = -n + rhs();
		Sys.println("ops " + out + " " + cmp + " " + neg + " " + n);
		var f:Float = 7.5;
		function frhs():Float {
			f = 1.0;
			return 2.0;
		}
		Sys.println("float " + (f / frhs()) + " " + (f + frhs()));
		var q:Null<Int> = 4;
		function qrhs():Int {
			q = 9;
			return 1;
		}
		Sys.println("nullable " + (q + qrhs()) + " " + q);
		var flag = 5;
		function frhs2():Int {
			flag = 0;
			return 3;
		}
		Sys.println("cond " + (flag > 2 && flag < frhs2() ? "yes" : "no") + " " + (if (flag < frhs2()) "lt" else "ge"));
	}

	static function arguments():Void {
		var n = 5;
		function bump():Int {
			n = 9;
			return 2;
		}
		Sys.println("args " + pair(n, bump()) + " " + n);
		n = 5;
		var list = [n, bump(), n];
		n = 5;
		var obj = {a: n, b: bump()};
		Sys.println("literals " + list + " " + obj.a + " " + obj.b);
		var arr = [10, 20, 30];
		var i = 0;
		function move():Int {
			i = 2;
			arr = [7, 8, 9];
			return 1;
		}
		Sys.println("index " + (arr[i] + move()) + " " + arr[i]);
		var box = new Box(4);
		function swapBox():Int {
			box = new Box(100);
			return 1;
		}
		Sys.println("receiver " + (box.x + swapBox()) + " " + box.plus(swapBox()));
		n = 5;
		Sys.println('interp ${n + bump()} $n');
	}

	static function nonCopy():Void {
		var s = "old";
		function srhs():String {
			s = "new";
			return "old";
		}
		Sys.println("string " + (s == srhs()) + " " + pairS(s, srhs()) + " " + s);
		var a = [1, 2];
		function arhs():Int {
			a = [3, 4, 5];
			return a.length;
		}
		Sys.println("array " + (a.length + arhs()) + " " + a.length);
	}

	static function main():Void {
		operators();
		arguments();
		nonCopy();
	}
}
