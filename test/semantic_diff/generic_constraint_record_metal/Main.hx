class Animal { public var name:String; public function new(n) name = n; public function speak():String return name + "!"; }
class Dog extends Animal { override public function speak():String return "woof " + name; }
typedef Box<T> = {value:T};
class Main {
	static function name<T:Animal>(box:{value:T}):String return box.value.name;
	static function speak<T:Animal>(box:Box<T>):String { box.value.name += "?"; return box.value.speak(); }
	static function all<T:Animal>(boxes:Array<Box<T>>):String return [for (b in boxes) b.value.speak()].join(",");
	static function maybe<T:Animal>(box:{?value:T}):String return box.value == null ? "none" : box.value.speak();
	static function keep<T:Animal>(box:Box<T>):Animal return box.value;
	static function find<T:Animal>(kind:Class<T>, all:Array<Animal>):Array<T> return [for (a in all) if (Std.isOfType(a, kind)) cast a];
	static function main() {
		var d = {value: new Dog("Rex")};
		Sys.println(name(d)); Sys.println(speak(d)); Sys.println(d.value.name); Sys.println(all([d, {value: new Dog("Bo")}]));
		Sys.println(maybe({value: new Animal("cat")})); Sys.println(maybe(({} : {?value:Animal}))); Sys.println(keep(d).speak());
		var dogs = find(Dog, [new Animal("a"), new Dog("b")]); Sys.println(dogs.length + dogs[0].speak());
	}
}
