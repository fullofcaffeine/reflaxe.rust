/**
	A closure that captures a parameter sees later reassignments of it, and its own updates reach the
	function, as for local variables (haxe_rust-oq8a): the parameter shares one cell.
**/
class Lift {
	public var v:Int;
	public var f:() -> Int;

	public function new(n:Int) {
		this.v = n;
		f = () -> n;
		n = n + 1;
	}
}

class Base {
	public var b:Int;

	public function new(x:Int) {
		b = x;
	}
}

class Kid extends Base {
	public var f:() -> Int;

	public function new(n:Int) {
		super(n);
		f = () -> n;
		n = n + 1;
	}
}

class Main {
	static function f(n:Int):Int {
		var g = () -> n;
		n = n + 1;
		return g();
	}

	static function counter(start:Int):() -> Int {
		var next = () -> start++;
		return next;
	}

	static function label(s:String):String {
		var get = () -> s;
		s += "!";
		return get();
	}

	static function main() {
		Sys.println(f(1));
		var c = counter(5);
		c();
		Sys.println(c());
		Sys.println(label("hi"));
		var adder = function(k:Int):Int {
			var read = () -> k;
			k *= 10;
			return read();
		};
		Sys.println(adder(3));
		var unchanged = function(v:Int):Int {
			var read = () -> v + 1;
			return read();
		};
		Sys.println(unchanged(4));
		Sys.println(both(2));
		var lift = new Lift(1);
		Sys.println(lift.v + " " + lift.f());
		var kid = new Kid(1);
		Sys.println(kid.b + " " + kid.f());
	}

	static function both(n:Int):Int {
		var bump = () -> n += 5;
		bump();
		n *= 2;
		// The read of `n` must not hold the cell while `bump()` writes it (haxe_rust-lqbc).
		return n + bump();
	}
}
