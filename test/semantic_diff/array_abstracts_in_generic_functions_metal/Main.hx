enum Color { Red; Rgb(r:Int); }
class Dog { public var name:String; public function new(name:String) this.name = name; public function toString():String return "Dog " + name; }
abstract Bag(Array<Color>) from Array<Color> {}
abstract Stack<T>(Array<T>) from Array<T> { public function top():T return this[this.length - 1]; }
abstract Crate(Bag) from Bag {}
class Box<T> { var value:T; public function new(value:T) this.value = value; public function text():String return "Box(" + Std.string(value) + ")"; }
class Main {
	static function show<T>(value:T):String return Std.string(value);
	static function all<T>(values:Array<T>):String return [for (value in values) show(value)].join("|");
	static function main() {
		var bag:Bag = [Red, Rgb(3)];
		Sys.println(show(bag) + new Box(bag).text());
		var crate:Crate = bag;
		Sys.println(show(crate));
		var colors:Stack<Color> = [Red];
		Sys.println(show(colors) + show(colors.top()));
		var one:Stack<Int> = [1];
		var nested:Stack<Stack<Int>> = [one];
		Sys.println(show(nested) + all([one, [2, 3]]));
		var dogs:Stack<Dog> = [new Dog("Rex")];
		Sys.println(show(dogs) + new Box(dogs).text());
		var gaps:Stack<Null<Int>> = [1, null];
		Sys.println(show(gaps));
		var none:Null<Bag> = null;
		Sys.println(show(none));
	}
}
