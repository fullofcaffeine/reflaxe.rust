interface Shape {
	function area():Int;
}

class Square implements Shape {
	public var side:Int;

	public function new(side:Int)
		this.side = side;

	public function area():Int
		return side * side;
}

class Big extends Square {}

typedef Holder = {
	shape:Shape,
	square:Square,
	?n:Int,
	?label:String,
	size:Float,
	f:Int->Int
};

class Store {
	public static var shared:Null<Int> = null;
	public static var total(get, set):Null<Int>;
	static var _total:Null<Int> = 1;

	static function get_total():Null<Int>
		return _total;

	static function set_total(value:Null<Int>):Null<Int>
		return _total = value;

	public var shape:Shape;
	public var n:Null<Int> = null;
	public var f:Int->Int;
	public var size:Float = 0;
	public var ratio:Null<Float> = null;
	public var amount:Int = 0;
	public var name:String = "";
	public var label:Null<String> = null;
	public var count(get, set):Null<Int>;

	var _count:Null<Int> = 5;

	public function new(shape:Shape) {
		this.shape = shape;
		f = Main.twice;
	}

	function get_count():Null<Int>
		return _count;

	function set_count(value:Null<Int>):Null<Int>
		return _count = value;
}

/** Assignments, `++` and `--` whose result is used (haxe_rust-4bvq, haxe_rust-sqsi, haxe_rust-2qq3). **/
class Main {
	public static function twice(n:Int):Int
		return n * 2;

	static function add(n:Int):Int
		return n + 1;

	static function give(holder:Holder):Null<Int>
		return holder.n = 6;

	static function area(shape:Shape):Int
		return shape.area();

	static function elements(numbers:Array<Null<Int>>, shapes:Array<Shape>):Void {
		var item:Null<Int> = (numbers[0] = 13);
		Sys.println(item + numbers[0]);
		var last = (shapes[1] = new Square(7));
		Sys.println(last.area() + shapes[1].area());
		numbers[1] = numbers[0] = 14;
		Sys.println(numbers[1] + numbers[0]);
	}

	static function next(items:Array<Int>):Null<Int>
		return items.pop();

	static function main():Void {
		elements([null, 1], [new Square(1), new Square(2)]);
		var items = [1, 2, 3];
		var x:Null<Int>;
		var total = 0;
		while ((x = next(items)) != null)
			total += x;
		Sys.println(total);
		var holder:Holder = {
			shape: new Square(1),
			square: new Square(1),
			size: 1,
			f: add
		};
		var got = (holder.shape = new Square(3));
		Sys.println(got.area() + holder.shape.area());
		Sys.println(area(holder.shape = new Big(4)));
		var square = (holder.square = new Big(5));
		Sys.println(square.side);
		var nullable:Null<Int> = (holder.n = 7);
		var plain:Int = (holder.n = 8);
		var sum = 1 + (holder.n = 9);
		Sys.println(nullable + plain + sum);
		Sys.println(give(holder));
		var label = (holder.label = "text");
		Sys.println(label + holder.label);
		var size = (holder.size = 2);
		Sys.println(size + 0.5);
		var f = (holder.f = twice);
		Sys.println(f(4) + holder.f(5));

		var store = new Store(new Square(2));
		var shape = (store.shape = new Big(3));
		Sys.println(shape.area() + store.shape.area());
		var number:Null<Int> = (store.n = 3);
		Sys.println(number + 1 + (store.n = 4));
		var g = (store.f = add);
		Sys.println(g(1) + store.f(2));
		var real = (store.size = 3);
		Sys.println(real + 0.5);
		var shared:Null<Int> = (Store.shared = 11);
		Sys.println(shared + Store.shared);
		var a:Null<Int> = null;
		var b:Null<Int> = null;
		a = b = 12;
		Sys.println(a + b);
		var first:Shape = new Square(1);
		var second:Shape = new Big(1);
		Sys.println(first.area() + second.area());
		first = second = new Square(6);
		Sys.println(first.area() + second.area());
		var numbers:Array<Null<Int>> = [null];
		var item:Null<Int> = (numbers[0] = 13);
		Sys.println(item + numbers[0]);
		var shapes:Array<Shape> = [new Square(1)];
		var last = (shapes[0] = new Square(7));
		Sys.println(last.area() + shapes[0].area());

		store.amount = store.n = 15;
		Sys.println(store.amount + store.n);
		store.size = store.ratio = 1.5;
		Sys.println(store.size + store.ratio);
		store.name = store.label = "both";
		Sys.println(store.name + store.label);
		store.count++;
		++store.count;
		store.count--;
		Sys.println(store.count);
		Sys.println(store.count++);
		Sys.println(++store.count);
		Store.total++;
		Sys.println(Store.total--);
		Sys.println(Store.total);
	}
}
