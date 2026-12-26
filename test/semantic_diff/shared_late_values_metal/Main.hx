interface Named { function name():String; }
class Dog implements Named { public var n:String; public function new(n) { this.n = n; } public function name() return n; }
class Main {
	static function pick(c:Bool):String {
		var n:Named;
		if (c) n = new Dog("a"); else n = new Dog("b");
		var f = () -> n.name();
		var out = f();
		n = new Dog("z");
		return out + f();
	}
	static function loop():String {
		var n:Named; var fs:Array<() -> String> = [];
		for (i in 0...3) { n = new Dog("d" + i); fs.push(() -> n.name()); }
		return [for (f in fs) f()].join(",");
	}
	static function plain(c:Bool):String { var n:Named; if (c) n = new Dog("p"); else n = new Dog("q"); var f = () -> n.name(); return f(); }
	static function show(n:Null<Named>):String return n == null ? "none" : n.name();
	static function main() {
		Sys.println(pick(true) + pick(false) + loop() + plain(true) + plain(false));
		var p:Null<Named> = new Dog("p"); var o:Null<Named> = null; o = (cast p : Named); Sys.println(o.name() + show((cast p : Named)) + show((p : Named)));
		var a:Named; var b:Named; try { a = new Dog("x"); b = a; } catch (e:String) { a = new Dog("y"); b = a; } Sys.println(a.name() + b.name());
	}
}
