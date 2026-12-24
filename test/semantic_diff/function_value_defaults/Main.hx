enum abstract Shade(Int) { var Dark = 1; var Light = 2; }
enum Unit { Meter; Foot; }
typedef Counter = { function next(?step:Int):Int; var scale:(Float, ?Float) -> Float; }

class Greeter {
	var used = 0;
	public function new() {}
	public function greet(name:String, mark:String = "!", n:Int = 3):String { used++; return name + mark + n + used; }
	public dynamic function pad(text:String, width:Int = 4):String return text + width;
	public function own():(String, ?String, ?Int) -> String return greet;
	public static function add(a:Int, b:Int = 10):Int return a + b;
	public static function shade(s:Shade = Light):Int return s == Light ? 20 : 10;
	public static function size(?unit:Unit, scale:Float = 2):String return (unit == null ? "none" : Std.string(unit)) + ":" + scale;
}

class Stepper {
	var at = 0;
	public function new() {}
	public function next(step:Int = 5):Int return at += step;
	public function scale(v:Float, by:Float = 1.5):Float return v * by;
}

class Holder<T> {
	public var make:(T, ?Int) -> String;
	public function new(make:(T, ?Int) -> String) this.make = make;
	public function run(value:T):String return make(value) + make(value, 7);
}

/** An optional parameter that a caller of a function value leaves out takes the function's own default. **/
class Main {
	static function apply(f:(Int, ?Int) -> Int):Int return f(1) + f(1, 1);
	static function maybe(n:Int):Null<Int> return n > 0 ? n : null;

	static function main() {
		var greeter = new Greeter();
		var bound = greeter.greet;
		Sys.println(bound("a") + bound("a", "?") + bound("a", "?", 1) + greeter.own()("b"));
		var add = Greeter.add;
		Sys.println(add(1) + " " + add(1, 2) + " " + add(1, maybe(0)) + " " + add(1, maybe(4)));
		Sys.println(apply(Greeter.add) + " " + apply((a, b = 100) -> a * b) + " " + apply((a, ?b) -> b == null ? -a : b));
		var shade = Greeter.shade; Sys.println(shade() + " " + shade(Dark));
		var size = Greeter.size; Sys.println(size() + " " + size(Foot) + " " + size(Meter, 3));
		function local(a:Float = 1.5, b:Bool = true, ?c:Int, d:String = "d"):String { a += 1; return a + ":" + b + ":" + c + d; }
		Sys.println(local() + " " + local(2) + " " + local(2, false, 3, "x"));
		var stepper = new Stepper();
		var counter:Counter = {next: stepper.next, scale: stepper.scale};
		Sys.println(counter.next() + " " + counter.next(1) + " " + counter.scale(2) + " " + counter.scale(2, 2));
		Sys.println(greeter.pad("p") + greeter.pad("p", 1));
		var pad = greeter.pad; Sys.println(pad("q") + pad("q", 2));
		greeter.pad = function(text, width = 9) return width + text;
		var again = greeter.pad; Sys.println(again("r") + again("r", 2));
		Sys.println(new Holder<String>((s, n = 8) -> s + n).run("h"));
		var choice = maybe(1) == null ? Greeter.add : (a, b = 50) -> a - b; Sys.println(choice(1));
		var kept = local; Sys.println(Reflect.compareMethods(local, kept) + " " + Reflect.compareMethods(add, choice));
		var list:Array<(?Int) -> Int> = [(v = 1) -> v, (v = 2) -> v * 10]; Sys.println([for (f in list) f() + f(3)].join(","));
	}
}
