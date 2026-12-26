interface Named { function name():String; }
class Animal implements Named { public function new() {} public function name() return "animal"; }
class Dog extends Animal { override public function name() return "dog"; public function bark() return "woof"; }
class Car implements Named { public function new() {} public function name() return "car"; }
class Main {
	static function kind(p:Null<Named>):String {
		if (p == null) return "none";
		var a = Std.isOfType((cast p : Named), Dog) ? "D" : "-";
		var b = Std.isOfType(p, Animal) ? "A" : "-";
		var d = Std.downcast((cast p : Named), Dog);
		return a + b + (d == null ? "" : d.bark());
	}
	static function own(p:Null<Animal>):Bool return Std.isOfType((cast p : Animal), Dog);
	static function main() {
		for (p in ([new Dog(), new Animal(), new Car()] : Array<Named>)) Sys.println(kind(p));
		Sys.println(kind(null));
		Sys.println(own(new Dog()) + " " + own(new Animal()));
	}
}
