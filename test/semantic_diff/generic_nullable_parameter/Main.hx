/**
	Values passed to a `Null<T>` parameter of generic code (haxe_rust-vqv3). A String or an object already
	has a null of its own, but the generated parameter is still `Option<T>`.
**/
class Item {
	public var name:String;

	public function new(name:String) {
		this.name = name;
	}
}

class Shape {
	public function new() {}

	public function name():String {
		return "shape";
	}
}

class Square extends Shape {
	override public function name():String {
		return "square";
	}
}

class Slot<T> {
	var value:Null<T>;

	public function new(value:Null<T>) {
		this.value = value;
	}

	public function isEmpty():Bool {
		return value == null;
	}

	public function set(?next:T):Bool {
		value = next;
		return value == null;
	}

	public function get():Null<T> {
		return value;
	}

	public function put(next:Null<T>):Bool {
		value = next;
		return value == null;
	}
}

class Box<T> {
	public var value:T;

	public function new(value:T) {
		this.value = value;
	}

	public function echo<U>(other:U):U {
		return other;
	}

	public function same<U>(other:Null<U>):Null<U> {
		return other;
	}

	public function hasNone<U>(other:Null<U>):Bool {
		return other == null;
	}
}

class Main {
	static function first<T>(list:Array<T>):Null<T> {
		return list.length == 0 ? null : list[0];
	}

	static function option<T>(?value:T):Bool {
		return value == null;
	}

	static function pass<T>(value:Null<T>):Null<T> {
		return value;
	}

	static function both<T>(?one:T, ?two:T):Int {
		return (one == null ? 0 : 1) + (two == null ? 0 : 2);
	}

	static function two<T>(list:Array<T>, value:Null<T>):Array<T> {
		var out = list.copy();
		if (value != null) {
			var a:T = value;
			var b:T = value;
			out.push(a);
			out.push(b);
		}
		return out;
	}

	static function repeated<T>(list:Array<T>, value:Null<T>, times:Int):Int {
		for (index in 0...times)
			if (value != null)
				list.push(value);
		var left = times;
		while (left > 0) {
			left--;
			if (value != null)
				list.push(value);
		}
		return list.length;
	}

	static function picked<T>(value:Null<T>, fallback:T, mode:Int):Bool {
		var kept:T = switch (mode) {
			case 0: fallback;
			case _: value;
		};
		return missing(kept) || value == null;
	}

	static function checked<T>(value:Null<T>):Bool {
		return missing(value) && missing(pass(value));
	}

	static function store<T>(list:Array<T>, index:Int, value:T):Void {
		list[index] = value;
	}

	static function chained<T>(value:Null<T>, fallback:T):T {
		var kept = pass(value);
		return kept == null ? fallback : kept;
	}

	static function twice(run:Void->Bool):String {
		return run() + "/" + run();
	}

	static function missing<T>(value:Null<T>):Bool {
		return value == null;
	}

	static function or<T>(value:Null<T>, fallback:T):T {
		return value == null ? fallback : value;
	}

	static function main():Void {
		var text = "abc" + Std.string(1);
		var item = new Item("one");
		var noItem:Null<Item> = null;
		var noText:Null<String> = null;
		var number:Null<Int> = 4;
		Sys.println(missing(text) + " " + missing("literal") + " " + missing(noText) + " " + text);
		Sys.println(missing(item) + " " + missing(noItem) + " " + item.name);
		Sys.println(missing(number) + " " + missing(3) + " " + missing([1]));
		Sys.println(or(text, "none") + " " + or(noText, "none") + " " + or(noItem, item).name + " " + or(number, 1));
		var slot = new Slot<String>(text);
		Sys.println(slot.isEmpty() + " " + slot.put(noText) + " " + slot.put(text));
		var items = new Slot<Item>(null);
		Sys.println(items.isEmpty() + " " + items.put(item) + " " + items.put(noItem));

		var found:Null<String> = first([text]);
		var lost:Null<String> = first([]);
		var foundItem:Null<Item> = first([item]);
		var lostItem:Null<Item> = first(([] : Array<Item>));
		Sys.println((found == text) + " " + (lost == null) + " " + (foundItem == null ? "none" : foundItem.name) + " " + (lostItem == null));
		Sys.println(first([7]) + " " + (first(([] : Array<Int>)) == null));
		Sys.println(option(text) + " " + option(noText) + " " + option(noItem) + " " + option(5));
		Sys.println(chained(text, "none") + " " + chained(noText, "none") + " " + chained(noItem, item).name + " " + chained(null, 2));

		var box = new Box<String>(text);
		Sys.println(box.value + " " + text + " " + box.same(item).name + " " + (box.same(noItem) == null) + " " + box.same(3));
		var optional = new Box<Null<String>>(noText);
		Sys.println((optional.value == null) + " " + (noText == null) + " " + box.echo(text) + text);
		Sys.println(box.hasNone(text) + " " + box.hasNone(noText) + " " + box.hasNone(noItem) + " " + box.hasNone(3));

		var loose:Dynamic = 5; // dynamic-usage-guard: allow a generic parameter whose type is Dynamic
		var nothing:Dynamic = null; // dynamic-usage-guard: allow a generic parameter whose type is Dynamic
		Sys.println(missing(loose) + " " + missing(nothing) + " " + option(nothing));
		var kind:Null<Class<Item>> = null;
		Sys.println(missing(pass(kind)) + " " + missing(pass(Item)));
		Sys.println(missing(Item) + " " + missing(kind));
		var callback:Null<Int->Int> = null;
		Sys.println(missing(callback) + " " + missing((n:Int) -> n + 1));

		Sys.println(twice(() -> missing(text)) + " " + twice(() -> missing(noItem)) + " " + twice(() -> new Box<String>(text).value == text));

		Sys.println(both(text) + " " + both(item) + " " + both([1]) + " " + both(4) + " " + both(text, "b") + " " + both(noText, "b"));
		Sys.println(new Slot<String>(text).set() + " " + new Slot<Item>(item).set() + " " + new Slot<Int>(1).set() + " " + new Slot<String>(text).set("x"));
		var any = new Slot<Dynamic>(1); // dynamic-usage-guard: allow a generic class whose type is Dynamic
		Sys.println(any.isEmpty() + " " + any.set() + " " + any.set("x") + " " + any.put(null));
		Sys.println(two([1], 2).join(",") + " " + two(["a"], text).join(",") + " " + two([item], noItem).length);
		Sys.println(repeated([1], 5, 2) + " " + repeated([], text, 3) + " " + repeated([item], noItem, 2));
		Sys.println(picked(text, "f", 1) + " " + picked(3, 4, 0));
		Sys.println(checked(text) + " " + checked(noItem) + " " + checked(number));
		var stored = [1, 2];
		store(stored, 1, 7);
		var names = ["a", "b"];
		store(names, 0, text);
		Sys.println(stored.join(",") + " " + names.join(","));

		var shape:Shape = new Square();
		var noShape:Null<Shape> = null;
		var maybeShape:Null<Shape> = shape;
		Sys.println(missing(shape) + " " + missing(noShape) + " " + missing(maybeShape) + " " + or(noShape, shape).name());
		var foundShape = first([shape]);
		var lostShape = first(([] : Array<Shape>));
		Sys.println((foundShape == null ? "none" : foundShape.name()) + " " + (lostShape == null));
		var square = new Square();
		Sys.println(new Box<Shape>(square).value.name() + " " + new Box<Shape>(shape).value.name() + " " + square.name());
		var shapes = new Slot<Shape>(shape);
		var kept = shapes.get();
		Sys.println((kept == null ? "none" : kept.name()) + " " + shapes.put(noShape) + " " + (shapes.get() == null) + " " + shapes.put(maybeShape));
	}
}
