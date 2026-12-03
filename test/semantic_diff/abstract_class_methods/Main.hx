/**
	An abstract class's own methods call its abstract methods, and code holding the base type calls them
	too; each call reaches the concrete subclass (haxe_rust-vdm6).
**/
abstract class Shape {
	public function new() {}

	public function describe():String {
		return name() + " with area " + area() + " scaled " + scaled(2);
	}

	public function scaled(factor:Int):Int {
		return area() * factor;
	}

	abstract public function name():String;

	abstract public function area():Int;
}

abstract class Polygon extends Shape {
	public function sides():String {
		return name() + " has " + corners() + " corners";
	}

	abstract public function corners():Int;
}

class Square extends Polygon {
	var side:Int;

	public function new(side:Int) {
		super();
		this.side = side;
	}

	public function name():String {
		return "square";
	}

	public function area():Int {
		return side * side;
	}

	public function corners():Int {
		return 4;
	}
}

class Circle extends Shape {
	var radius:Int;

	public function new(radius:Int) {
		super();
		this.radius = radius;
	}

	public function name():String {
		return "circle";
	}

	public function area():Int {
		return 3 * radius * radius;
	}

	override public function scaled(factor:Int):Int {
		return super.scaled(factor) + 1;
	}
}

interface Named {
	function label():String;
	function rename(prefix:String):Void;
}

abstract class Base implements Named {
	public var log:Array<String> = [];

	public function new() {}

	public function run(times:Int):String {
		for (i in 0...times)
			step(i);
		rename("x");
		return label() + ":" + log.join(",");
	}

	abstract function step(i:Int):Void;

	abstract public function toString():String;
}

abstract class Box<T> {
	public function new() {}

	public function twice():Int {
		return size() * 2;
	}

	abstract public function size():Int;

	abstract public function first():T;
}

class IntBox extends Box<Int> {
	var items:Array<Int>;

	public function new(items:Array<Int>) {
		super();
		this.items = items;
	}

	public function size():Int {
		return items.length;
	}

	public function first():Int {
		return items[0];
	}
}

class Worker extends Base {
	var name:String = "worker";

	public function new() {
		super();
	}

	function step(i:Int):Void {
		log.push("s" + i);
	}

	public function label():String {
		return name;
	}

	public function rename(prefix:String):Void {
		name = prefix + name;
	}

	public function toString():String {
		return "Worker(" + name + ")";
	}
}

abstract class Counter {
	public function new() {}

	public function next():Int {
		return current() + 1;
	}

	public function label(self:Int):String {
		return describeSelf(self) + "!";
	}

	abstract public function current():Int;

	abstract public function describeSelf(self:Int):String;
}

abstract class RestatedCounter extends Counter {
	abstract override public function current():Int;
}

class FiveCounter extends RestatedCounter {
	public function new() {
		super();
	}

	public function current():Int {
		return 5;
	}

	public function describeSelf(self:Int):String {
		return "self=" + self;
	}
}

class Main {
	static function main() {
		var shapes:Array<Shape> = [new Square(3), new Circle(2)];
		for (shape in shapes)
			Sys.println(shape.describe() + " / " + shape.name() + " / " + shape.area());
		var polygon:Polygon = new Square(5);
		Sys.println(polygon.sides() + " / " + polygon.describe());
		interfaceAndGenericCases();
		var counter:Counter = new FiveCounter();
		Sys.println(counter.next() + " " + counter.current() + " " + counter.label(7));
	}

	/** Interface methods an abstract class leaves to subclasses, abstract Void and toString methods, and a generic abstract class. **/
	static function interfaceAndGenericCases() {
		var w = new Worker();
		var base:Base = w;
		Sys.println(base.run(3));
		var named:Named = w;
		named.rename("y");
		Sys.println(named.label());
		Sys.println(Std.string(base) + " " + base.toString());
		var box:Box<Int> = new IntBox([4, 5, 6]);
		Sys.println(box.twice() + " " + box.first() + " " + box.size());
	}
}
