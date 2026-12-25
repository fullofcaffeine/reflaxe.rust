interface P { function price(rate:Float = 1.0, label:String = "i"):String; }
class A implements P {
	public function new(start:Float = 0.5, on:Bool = true) { Sys.println(start + " " + on); }
	public function price(rate:Float = 2.5, label:String = "a"):String return rate + label;
}
class B extends A {
	public function new(s:Null<Float>, o:Null<Bool>) { super(s, o); }
	override public function price(rate:Float = 3.5, label:String = "b"):String { var n:Null<Float> = null; return rate + label + super.price(n, null); }
}
class Main {
	static function f(x:Float = 1.5, i:Int = 3):String return x + "," + i;
	static function main() {
		var n:Null<Float> = null; var k:Null<Int> = null;
		Sys.println(f(n, k)); Sys.println(f(2, 4)); Sys.println(f());
		n = 0; k = 0;
		Sys.println(f(n, k));
		n = null;
		var a = new A(n); Sys.println(a.price(n)); Sys.println(new B(n, null).price(n, null));
		var g = f; Sys.println(g(n, k));
		var d:Dynamic = null; // dynamic-usage-guard: allow an untyped null is one of the tested arguments
		Sys.println(f(d, d));
	}
}
