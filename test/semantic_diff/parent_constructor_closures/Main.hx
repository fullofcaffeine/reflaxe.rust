class Base {
	public var run:Void->Int;
	public var show:Void->String;

	final list:Array<Int> = [];

	public function new(n:Int, label:String, items:Array<Int>) {
		run = () -> {
			list.push(n);
			return list.length + n;
		};
		show = () -> label + ":" + items.length;
		items.push(n);
		var doubled = n * 2;
		var inner = () -> doubled + n;
		list.push(inner());
		for (item in items) {
			var each = () -> item + n;
			list.push(each());
		}
	}

	public function text():String
		return list.join(",");
}

class Child extends Base {
	public var own:Int;

	public function new(start:Int) {
		var n = 100;
		var label = "child";
		super(start + 1, "base", [n]);
		own = n;
		list.push(label.length);
	}
}

class Named extends Base {
	public function new(items:Int, n:String) {
		super(items, n, [items, items]);
		show = () -> n + items;
	}
}

class Counter extends Base {
	public function new() {
		var count = 3;
		super(count++, "c" + count, []);
		list.push(count);
	}
}

/** Closures in a parent constructor that capture its parameters (haxe_rust-2txr). **/
class Main {
	static function report(base:Base):Void {
		Sys.println(base.show() + " " + base.run() + " " + base.run() + " " + base.text());
	}

	static function main():Void {
		report(new Base(1, "plain", [5]));
		var child = new Child(6);
		report(child);
		Sys.println(child.own);
		report(new Named(4, "named"));
		report(new Counter());
	}
}
