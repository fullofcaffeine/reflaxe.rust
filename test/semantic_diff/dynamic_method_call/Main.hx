// Methods called by name on untyped objects (haxe_rust-nzxk).
interface Named { function name():String; }
class Animal implements Named {
	public var legs = 4;
	public function new() {}
	public function name():String return "animal";
	public function speak(times:Int):String return [for (_ in 0...times) name()].join(" ");
	public function meet(other:Named):String return name() + " meets " + other.name();
	public function grow():Void legs++;
}
class Dog extends Animal {
	override public function name():String return "dog";
	public function fetch(what:String, ?fast:Bool):String return name() + " fetches " + what + (fast ? "!" : "");
}
class Pair<A> {
	var a:A;
	public function new(a:A) this.a = a;
	public function count():Int return 2;
	public function first():A return a;
}
class Main {
	static function main() {
		var d:Dynamic = new Dog(); // dynamic-usage-guard: allow the test calls methods of untyped objects
		Sys.println(d.name());
		Sys.println(d.speak(2));
		Sys.println(d.fetch("ball"));
		Sys.println(d.fetch("ball", true));
		d.grow();
		Sys.println(d.legs);
		Sys.println(d.meet(new Animal()));
		var a:Animal = new Dog();
		var e:Dynamic = a; // dynamic-usage-guard: allow the test calls methods of untyped objects
		Sys.println(e.meet(d));
		var speak:Dynamic = d.speak; // dynamic-usage-guard: allow the test calls methods of untyped objects
		Sys.println(speak(1));
		var typed:Int->String = d.speak;
		Sys.println(typed(3));
		Sys.println(Reflect.callMethod(d, Reflect.field(d, "speak"), [2]));
		Sys.println(Reflect.isFunction(d.speak) + " " + Reflect.isFunction(d.legs));
		var p:Dynamic = new Pair("x"); // dynamic-usage-guard: allow the test calls methods of untyped objects
		Sys.println(p.count());
		try { d.nothing(); } catch (error:Dynamic) Sys.println("no such method"); // dynamic-usage-guard: allow the test calls methods of untyped objects
		for (item in ([d, e] : Array<Dynamic>)) Sys.println(item.name()); // dynamic-usage-guard: allow the test calls methods of untyped objects
	}
}
