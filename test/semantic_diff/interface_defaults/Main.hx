interface P { function price(rate:Float = 1.0, ?n:Int, count:Int = 2, on:Bool = true, label:String = "i"):String; }
interface Q extends P { function more(x:Int = 3):Int; }
class A implements P {
	public function new() {}
	public function price(rate:Float = 2.5, ?n:Int, count:Int = 7, on:Bool = false, label:String = "a"):String return rate + "," + n + "," + count + "," + on + "," + label;
}
class C implements Q {
	public function new() {}
	public function price(rate:Float = 9, ?n:Int, count:Int = 8, on:Bool = true, label:String = "c"):String return "c" + rate + "," + n + "," + count + "," + on + "," + label;
	public function more(x:Int = 4):Int return x + 1;
}
class Box<T:P> { final v:T; public function new(v:T) this.v = v; public function show():String return v.price(); }
class Main {
	static function gen<T:P>(v:T):String return v.price(4);
	static function main() {
		var all:Array<P> = [new A(), new C()];
		var k:Null<Int> = null;
		for (p in all) { Sys.println(p.price()); Sys.println(p.price(1, 2, 3, true, "x")); Sys.println(p.price(1.5, k, k)); Sys.println(gen(p)); }
		var q:Q = new C();
		Sys.println(q.price(5)); Sys.println(q.more() + q.more(10)); Sys.println((q : P).price());
		var f = all[0].price; Sys.println(f()); Sys.println(f(3, 4));
		Sys.println(new Box(new A()).show()); Sys.println(gen(new C())); Sys.println(new A().price());
	}
}
