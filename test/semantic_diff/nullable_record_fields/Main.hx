enum Color {
	Red;
	Mix(amount:Int);
}

typedef Options = {
	?color:Color,
	?name:String,
	?count:Int,
	?ratio:Float,
	?on:Bool,
	?items:Array<Int>
};

typedef Slots = {color:Null<Color>, name:Null<String>, count:Null<Int>};
typedef Nested = {?inner:Options};

/** Record fields that may be null, reached through types that agree and differ about it (haxe_rust-y8as). **/
class Main {
	static function show(options:Options):Void {
		Sys.println(options.color + " " + options.count + " " + options.ratio + " " + options.on + " " + options.items);
		Sys.println(options.name == null ? "no name" : options.name);
	}

	static function showSlots(slots:Slots):Void {
		Sys.println(slots.color + " " + slots.count);
		Sys.println(slots.name == null ? "no name" : slots.name);
	}

	static function paint(options:Options):Void {
		options.color = Mix(9);
		options.name = "painted";
	}

	static function clear(options:Options):Void {
		options.color = null;
		options.count = null;
		options.name = null;
	}

	static function setCount(options:{?count:Int}):Void
		options.count = 5;

	static function maybeName(present:Bool):Null<String>
		return present ? "p" : null;

	static function main():Void {
		var required:{count:Int} = {count: 1};
		setCount(required);
		Sys.println(required.count);
		show({color: Mix(2), name: "a", count: 3, ratio: 1.5, on: true, items: [1]});
		show({color: null, name: null, count: null});
		show({});
		showSlots({color: Red, name: "b", count: 4});
		showSlots({color: null, name: null, count: null});

		var plain = {color: Red, name: "plain"};
		show(plain);
		paint(plain);
		Sys.println(Std.string(plain.color) + plain.name);

		var options:Options = {count: 1};
		options.count = 2;
		show(options);
		clear(options);
		show(options);

		// Values of other types than the field's own.
		options.count = 6;
		options.ratio = options.count;
		show(options);
		var anything:Dynamic = options; // dynamic-usage-guard: allow the test writes record fields through an untyped value
		anything.ratio = 9;
		anything.name = null;
		show(options);

		// Updates in place.
		options.count += 4;
		options.count++;
		Sys.println(--options.count);
		options.ratio *= 2;
		options.ratio -= options.count;
		options.name = "n";
		options.name += "+";
		options.name += maybeName(false);
		options.name += maybeName(true);
		show(options);
		var tags = {tag: "t", other: 1};
		tags.tag += tags.other;
		tags.tag += tags.tag + "/";
		var kept = tags.tag += "!";
		Sys.println(kept + tags.tag);
		var missing:Options = {};
		missing.name += "x";
		show(missing);
		required.count += options.count;
		setCount(required);
		required.count++;
		Sys.println(required.count);
		options.count = null;
		var failed = "none";
		try {
			options.count += 1;
		} catch (e:haxe.Exception) {
			failed = "caught";
		}
		Sys.println(failed);

		var nested:Nested = {inner: {color: Mix(5)}};
		show(nested.inner);

		var maybeColor:Null<Color> = Mix(7);
		var maybeCount:Null<Int> = 8;
		show({color: maybeColor, count: maybeCount});
		maybeColor = null;
		maybeCount = null;
		show({color: maybeColor, count: maybeCount});
		Sys.println(Reflect.field(options, "count") == null);
		Reflect.setField(options, "count", 12);
		show(options);
		Sys.println(Reflect.hasField(options, "count"));
	}
}
