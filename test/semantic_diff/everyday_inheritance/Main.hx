// inheritance, super, abstract classes, static init, toString, casts, is
abstract class Animal { public final name:String; var energy = 10; static var all:Array<Animal> = []; public function new(name) { this.name = name; all.push(this); } abstract function sound():String;
	public function speak(?times:Int = 1):String { energy -= times; return [for (_ in 0...times) sound()].join(" "); } public function toString() return Type.getClassName(Type.getClass(this)) + "(" + name + "," + energy + ")"; public static function each(f:Animal->Void) for (a in all) f(a); }
class Dog extends Animal { public var tricks:Array<String>; public function new(n, ?t:Array<String>) { super(n); tricks = t ?? []; } function sound() return "woof"; override function speak(?times = 2) return super.speak(times) + "!"; }
class Puppy extends Dog { public function new(n) super(n, ["sit"]); override function sound() return "yip"; }
class Cat extends Animal { function sound() return "meow"; public function purr() return "purr"; }
class Counter { public static var made(default, null) = 0; public static inline final MAX = 3; public static function make():Null<Counter> return made < MAX ? new Counter() : null; function new() made++; }
class Main { static var order:Array<String> = init("static"); static function init(s:String) return [s];
	static function main() { var d = new Dog("rex"); var p = new Puppy("bit"); var c = new Cat("tom"); order.push("main"); Sys.println(order);
		Animal.each(a -> { Sys.println(a.speak()); Sys.println(a); if (a is Dog) Sys.println("tricks " + (cast a : Dog).tricks); if (Std.isOfType(a, Cat)) Sys.println(cast(a, Cat).purr()); });
		var a:Animal = p; try { cast(a, Cat).purr(); } catch (e) Sys.println("bad cast"); Sys.println(Std.downcast(a, Cat) == null); Sys.println(a == p); Sys.println(p.speak(3));
		while (Counter.make() != null) {} Sys.println(Counter.made); var xs:Array<Animal> = [d, p, c]; Sys.println(xs.indexOf(p)); Sys.println(xs.map(x -> x.name).join("/")); Sys.println("" + d + p); } }
