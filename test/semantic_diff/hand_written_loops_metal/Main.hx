import haxe.ds.IntMap;

/** An `IntMap` with a subclass: loops over it must not read the fields of `IntMap` itself. **/
class Labels extends IntMap<String> {}

/** The loop is the whole constructor, and Haxe puts the first value of `sum` before it. **/
class Total {
	public var sum = 0;

	public function new(numbers:Array<Int>)
		for (index => number in numbers)
			sum += index * number;
}

/** Loops that only look like the ones Haxe makes for `for (item in array)` (haxe_rust-ytik, haxe_rust-82c4). **/
class Main {
	static function counterAfterAdvance(a:Array<Int>):Void {
		var i = 0;
		while (i < a.length) {
			var x = a[i];
			i++;
			Sys.println(i + " " + x);
		}
	}

	static function steps(a:Array<Int>):Void {
		{
			var i = 0;
			while (i < a.length) {
				var x = a[i];
				i = i + 2;
				Sys.println("by two " + x);
			}
		}
		{
			var i = 1;
			while (i < a.length) {
				var x = a[i];
				i++;
				Sys.println("from one " + x);
			}
		}
		{
			var i = 0;
			while (i < a.length) {
				var x = a[a.length - 1 - i];
				i++;
				Sys.println("backwards " + x);
			}
		}
		{
			var i = 0;
			while (i < a.length) {
				var x = a[i];
				i += 1;
				Sys.println("plain " + x);
			}
		}
	}

	/** The names are those of Haxe's own loop variables. **/
	static function wholeBody(a:Array<Int>):Void {
		var _g = 0;
		while (_g < a.length) {
			var x = a[_g];
			_g = _g + 2;
			Sys.println("whole " + x);
		}
	}

	static function iterator(a:Array<Int>):Void {
		var pairs = a.keyValueIterator();
		while (pairs.hasNext()) {
			var pair = pairs.next();
			var index = pair.key;
			var item = pair.value;
			Sys.println(index + ":" + item + " " + pairs.hasNext() + " " + pair.key);
		}
	}

	static function changedItem():Void {
		var numbers = [1, 2, 3];
		for (index => item in numbers) {
			item *= 2;
			Sys.println(index + item);
		}
		for (index => item in numbers)
			Sys.println(index + item);
		Sys.println(numbers.length);
	}

	static function nested(a:Array<Int>):Void {
		for (i => x in a)
			for (j => y in a)
				Sys.println(i * 10 + j + x * y);
	}

	static function subclass():Void {
		var labels = new Labels();
		labels.set(2, "two");
		for (key => value in labels)
			Sys.println(key + value);
		var plain:IntMap<String> = labels;
		for (key => value in plain)
			Sys.println(value + key);
	}

	static function replacedByClosure():Void {
		var numbers = [1, 2, 3, 4];
		var replace = () -> numbers = [9, 9, 9, 9];
		for (number in numbers) {
			replace();
			Sys.println("replaced " + number);
		}
		numbers = [1, 2, 3, 4];
		for (index => number in numbers) {
			replace();
			Sys.println("held " + index + number);
		}
	}

	static function main() {
		replacedByClosure();
		Sys.println(new Total([5, 6, 7]).sum);
		var numbers = [1, 2, 3, 4, 5];
		counterAfterAdvance(numbers);
		steps(numbers);
		wholeBody(numbers);
		iterator(numbers);
		changedItem();
		nested([1, 2]);
		subclass();
		// Assigning to a loop variable of this type converts the value.
		var mixed:Array<Dynamic> = [1, "two"]; // dynamic-usage-guard: allow the case needs an untyped item
		for (index => item in mixed) {
			item = Std.string(item) + "!";
			Sys.println(index + " " + item);
		}
	}
}
