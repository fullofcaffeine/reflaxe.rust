/** `return;` inside constructors, also in a parent constructor, which must end only its own part (haxe_rust-v71t). **/
class Guarded {
	public var size:Int = 1;
	public var label:String = "start";

	public function new(size:Int) {
		if (size < 0)
			return;
		this.size = size;
		for (index in 0...10) {
			if (index == size) {
				label = "found " + index;
				return;
			}
		}
		var check = function(value:Int):Int {
			if (value > 20)
				return 20;
			return value;
		};
		var run = function():Void {
			if (size > 100)
				return;
			label = "ran";
		};
		run();
		label += " " + check(size);
	}
}

class Child extends Guarded {
	public var extra:Int = 0;

	public function new(size:Int) {
		super(size);
		extra = 5;
		if (size == 3)
			return;
		extra = 6;
	}
}

class GrandChild extends Child {
	public function new(size:Int) {
		var doubled = size * 2;
		super(doubled);
		switch (doubled) {
			case 6:
				label += "!";
				return;
			case _:
		}
		extra++;
	}
}

class Main {
	static function show(value:Guarded):String {
		return value.size + " " + value.label;
	}

	static function main():Void {
		for (size in [-1, 3, 15, 200])
			Sys.println(show(new Guarded(size)));
		for (size in [-1, 3, 15]) {
			var child = new Child(size);
			Sys.println(show(child) + " " + child.extra);
			var grand = new GrandChild(size);
			Sys.println(show(grand) + " " + grand.extra);
		}
	}
}
