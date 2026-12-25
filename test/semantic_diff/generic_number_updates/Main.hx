// Calculations with nullable generic numbers, and generic numbers in a child that fixes them (haxe_rust-yo5t).
class Sq<T:Float> {
	public var side:T;
	public function new(s:T) side = s;
	public function mix(i:Int, f:Float):Float return side % i + f % side + i % side;
	public function sum(i:Int):Float return i + side * i - i / side;
}
class FloatSq extends Sq<Float> { public function new() super(2.5); }
class IntSq extends Sq<Int> { public function new() super(5); }
class Main {
	static function rem<T:Float>(a:Null<T>, b:T):Null<T> { var x = a; x %= b; return x; }
	static function add<T:Float>(a:Null<T>, b:T):Null<Float> { var x:Null<Float> = a; x += b; return x; }
	static function ints(a:Null<Int>, b:Int) { a %= b; a += b; a -= 1; a <<= 1; return a; }
	static function floats(a:Null<Float>, b:Float) { a %= b; a /= b; return a; }
	static function main() {
		Sys.println(new FloatSq().mix(2, 7.25)); Sys.println(new Sq<Int>(7).mix(2, 7.25)); Sys.println(new IntSq().mix(2, 7.25));
		Sys.println(new FloatSq().sum(4)); Sys.println(new IntSq().sum(4));
		Sys.println(rem(9, 4)); Sys.println(rem(-7.5, 2.0)); Sys.println(add(9, 4)); Sys.println(add(1.5, 4.0));
		Sys.println(ints(9, 4)); Sys.println(floats(9.5, 4));
	}
}
