interface Named { function name():String; }
class Animal implements Named { public function new() {} public function name():String return "animal"; }
class Dog extends Animal { override public function name():String return "dog"; public function bark():String return "wuff"; }
class Pen {
	var dog = new Dog();
	public function new() {}
	public function pick():Dog return dog;
	public function maybe(some:Bool):Null<Dog> return some ? dog : null;
}
class Main {
	static function first<T:{function pick():Animal;}>(pen:T):String return pen.pick().name();
	static function same<T:{function pick():Animal;}>(pen:T):Bool return pen.pick() == pen.pick();
	static function maybe<T:{function maybe(some:Bool):Null<Animal>;}>(pen:T, some:Bool):String {
		var found = pen.maybe(some);
		return found == null ? "none" : found.name();
	}
	static function main() {
		var pen = new Pen();
		Sys.println(first(pen) + " " + same(pen) + " " + maybe(pen, true) + " " + maybe(pen, false));
		var record:{function pick():Animal;} = pen;
		Sys.println(record.pick().name() + " " + (record.pick() == pen.pick()));
		var asNamed:{function pick():Named;} = pen;
		Sys.println(asNamed.pick().name());
		Sys.println(pen.pick().bark());
	}
}
