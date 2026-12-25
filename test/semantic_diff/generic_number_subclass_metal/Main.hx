// Number classes with a type parameter: a child with a fixed type inherits the arithmetic, and `%` never fails for -1.
class Sq<T:Float> { var s:T; public function new(s:T) this.s = s; public function area():T return s * s; public function half():Float return s / 2; public function left(n:T):T return s % n; }
class ISq extends Sq<Int> { public function odd():Bool return area() % 2 == 1; }
class FSq extends Sq<Float> { public function whole():Int return Std.int(area()); }
class Main {
	static function rem<T:Int>(a:T, b:T):T return a % b;
	static function remf<T:Float>(a:T, b:T):T { var r = a; r %= b; return r; }
	static function main() {
		var i = new ISq(3); Sys.println(i.area() + " " + i.odd() + " " + i.half() + " " + i.left(2));
		var f = new FSq(1.5); Sys.println(f.area() + " " + f.whole() + " " + f.half() + " " + f.left(1));
		Sys.println(rem(-2147483648, -1) + " " + rem(-7, 3) + " " + rem(7, -3)); Sys.println(remf(-2147483648, -1) + " " + remf(7.5, 2) + " " + remf(9, 4));
	}
}
