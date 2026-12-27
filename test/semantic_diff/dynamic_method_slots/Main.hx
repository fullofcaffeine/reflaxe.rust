class Shape {
	public var size:Int;
	public function new(size:Int) { this.size = size; }
	public dynamic function area():Int return size * size;
	public dynamic function label(prefix:String, times:Int = 2, ?end:String):String {
		var out = prefix; for (_ in 0...times) out += size; return end == null ? out : out + end;
	}
	public dynamic function notify():Void Sys.println("notify " + size);
	public function twice():Int return area() + area();
	public function bound():Void->Int return area;
}
class Big extends Shape {
	public function new() { super(3); label = (p, t = 1, ?e) -> p + "ctor" + t; }
	override dynamic public function area():Int return size * 10;
}
class Cell<T> {
	var value:T;
	public function new(value:T) this.value = value;
	public dynamic function read():T return value;
	public dynamic function accept(next:T):Bool { value = next; return true; }
}
class Early {
	public var log = "";
	public function new() { log += step(1); step = n -> "own" + n; log += step(2); }
	public dynamic function step(n:Int):String return "default" + n;
}
class Main {
	static function main() {
		var s = new Shape(4);
		Sys.println(s.area() + " " + s.twice() + " " + s.label("a") + " " + s.label("b", 1) + " " + s.label("c", 1, "!"));
		s.notify();
		var f = s.area; s.size = 5; Sys.println(f() + " " + s.bound()());
		// The interpreter says that `s.area == s.area` is false; other targets say true. They agree here.
		Sys.println(Reflect.compareMethods(s.area, s.area) + " " + Reflect.compareMethods(f, s.area));
		s.area = () -> 7; Sys.println(s.area() + " " + s.twice() + " " + f());
		var g = () -> 7; s.area = g; Sys.println((s.area == g) + " " + (s.area == s.area));
		s.notify = () -> Sys.println("replaced"); s.notify();
		var old = s.label; s.label = (p, t = 2, ?e) -> "<" + old(p, t, e) + ">"; Sys.println(s.label("d", 3));
		var b = new Big(); Sys.println(b.area() + " " + b.twice() + " " + b.label("x", 4));
		var up:Shape = b; Sys.println(up.area() + " " + up.twice()); up.notify();
		var c = new Cell("one"); Sys.println(c.read() + " " + c.accept("two") + " " + c.read());
		c.read = () -> "fixed"; Sys.println(c.read());
		var n = new Cell(3); var r = n.read; n.accept(8); Sys.println(r() + 1);
		Sys.println(new Early().log);
		s.area = null; Sys.println(s.area == null);
		try { s.area(); Sys.println("called"); } catch (e:haxe.Exception) Sys.println("null call");
	}
}
