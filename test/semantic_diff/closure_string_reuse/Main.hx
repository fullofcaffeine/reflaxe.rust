/**
	A String that a closure captures and reads once (haxe_rust-c7w4). The closure can run again, so passing
	the String by value must not move it out of the closure.
**/
enum Tag {
	Named(name:String);
}

class Item {
	public var name:String;

	public function new(name:String) {
		this.name = name;
	}

	public function named(other:String):Bool {
		return name == other;
	}
}

class Main {
	static var last:String = "";

	static function repeat(run:Void->String):String {
		return run() + run();
	}

	static function size(text:String):Int {
		return text.length;
	}

	static function optional(text:Null<String>):Int {
		return text == null ? -1 : 1;
	}

	static function one<T>(value:T):Int {
		return 1;
	}

	static function twice(run:Void->Int):Int {
		return run() + run();
	}

	static function main():Void {
		var text = "abc" + Std.string(1);
		var maybe:Null<String> = text;
		var nothing:Null<String> = null;
		Sys.println(twice(() -> size(text)));
		Sys.println(twice(() -> optional(maybe)));
		Sys.println(twice(() -> optional(nothing)));
		Sys.println(twice(() -> one(text)));
		Sys.println(twice(() -> one(maybe)));
		var nested = () -> twice(() -> size(text));
		Sys.println(nested() + nested());
		var item = new Item("abc1");
		Sys.println(repeat(() -> text));
		Sys.println(repeat(() -> new Item(text).name));
		Sys.println(repeat(() -> [text].join(",")));
		Sys.println(repeat(() -> Std.string(item.named(text))));
		Sys.println(repeat(() -> switch (Named(text)) {
			case Named(name): name;
		}));
		Sys.println(repeat(() -> {name: text}.name));
		Sys.println(repeat(() -> {
			last = text;
			item.name = text;
			var copy = text;
			return copy + last + item.name;
		}));
		for (index in 0...2) {
			var part = "p" + index;
			Sys.println(twice(() -> size(part)) + part);
		}
	}
}
