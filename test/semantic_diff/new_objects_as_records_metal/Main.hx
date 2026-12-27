typedef Runner = { function run():Int; }
typedef Sized = { var size:Int; function name():String; }
class Gen<T> { public var size:Int = 2; final item:T; public function new(item:T) this.item = item; public function run():Int return size * 3; public function name():String return "gen " + item; }
class Meth { public var size = 1; public function new() {} public function run():Int return size; public function name():String return "meth"; public function asRunner():Runner return this; public function asSized():Sized return this; }
class Sub extends Meth { public function new() { super(); size = 9; } override function name():String return "sub"; }
class Main {
	static function use(r:Runner):Int return r.run();
	static function make():Runner return new Gen("made");
	static function main() {
		var direct:Runner = new Gen(6);
		Sys.println(direct.run());
		Sys.println(use(new Gen(6)) + " " + use(new Meth()) + " " + use(new Sub()) + " " + make().run());
		var all:Array<Runner> = [new Meth(), new Sub(), new Gen("x")];
		Sys.println([for (r in all) r.run()]);
		var sized:Sized = new Gen(1.5);
		sized.size = 7;
		Sys.println(sized.name() + " " + sized.size);
		var list:Array<Sized> = [new Sub(), new Meth()];
		list.push(new Gen(true));
		for (s in list) Sys.println(s.name() + s.size);
		Sys.println(new Meth().asRunner().run() + " " + new Sub().asRunner().run() + " " + new Sub().asSized().name());
		var sub = new Sub(), view = sub.asSized();
		view.size = 20;
		Sys.println(sub.size + " " + sub.asRunner().run());
		var held = {inner: (new Sub() : Sized)};
		Sys.println(held.inner.name());
	}
}
