class Counter {
	public var plain:Int = 0;
	public var maybe:Null<Int> = 1;
	public var ratio:Null<Float> = 1.5;

	public function new() {}

	public function run(extra:Null<Int>):Void {
		plain += extra;
		plain = plain + extra;
		maybe += 2;
		maybe++;
		--maybe;
		maybe -= extra;
		ratio *= 2;
		ratio += extra;
		ratio++;
	}
}

/** Updates of `Null<Int>` and `Null<Float>` values, and of number maps (haxe_rust-qjy8, haxe_rust-y8b9). **/
class Main {
	static var total:Null<Int> = 4;

	static function maybe(value:Int):Null<Int>
		return value > 0 ? value : null;

	static function check(name:String, run:Void->Void):Void {
		try {
			run();
			Sys.println(name + " ok");
		} catch (e:haxe.Exception) {
			Sys.println(name + " null");
		}
	}

	static function main():Void {
		var count = maybe(3);
		count++;
		count += 2;
		count *= 3;
		count -= maybe(1);
		count <<= 2;
		Sys.println(count);
		Sys.println(count++ + 1);
		Sys.println(++count + 1);
		Sys.println((count += 5) + 1);

		var ratio:Null<Float> = 1.0;
		ratio += 2.0;
		ratio /= 2;
		ratio += maybe(1);
		ratio--;
		Sys.println(ratio);

		var shared = maybe(1);
		var bump = () -> shared += 10;
		bump();
		shared++;
		Sys.println(shared);

		total += 6;
		total--;
		Sys.println(total);

		var list:Array<Null<Int>> = [1, null];
		list[0] += 4;
		list[0]++;
		Sys.println(list[0]);

		var counter = new Counter();
		counter.run(3);
		counter.maybe += 100;
		Sys.println([counter.plain, counter.maybe].join(",") + " " + counter.ratio);

		var words = ["a" => 1];
		words["a"]++;
		words["a"] += 5;
		words["b"] = 0;
		words["b"]--;
		Sys.println(words["a"] + " " + words["b"]);
		for (word in ["x", "y", "x"])
			words[word] = words.exists(word) ? words[word] + 1 : 1;
		Sys.println(words["x"] + " " + words["y"]);
		var rates = [1 => 0.5];
		rates[1] *= 4;
		rates[1] += 1;
		Sys.println(rates[1]);

		check("add", () -> {
			var none = maybe(0);
			none += 1;
		});
		check("step", () -> {
			var none = maybe(0);
			none++;
		});
		check("map", () -> words["missing"] += 1);
		check("right", () -> {
			var some = 1;
			some += maybe(0);
		});
		check("list", () -> list[1]--);

		HeldMaps.run();
	}
}

/** Updates of maps held in a field and in a static (haxe_rust-x7n5 with haxe_rust-y8b9). **/
class HeldMaps {
	static var shared:Map<String, Int> = [];

	final counts:Map<Int, Float> = [];

	function new() {}

	public static function run():Void {
		var held = new HeldMaps();
		held.counts[1] = 1.5;
		held.counts[1] += 2;
		held.counts[1]++;
		shared["a"] = 1;
		shared["a"]++;
		shared["a"] *= 5;
		var before = shared["a"]--;
		Sys.println(held.counts[1] + " " + shared["a"] + " " + before);
	}
}
