/**
	Reading Int, Float and Bool arrays outside their bounds gives zero or false, as on other static
	targets, and updating such an element extends the array. The expected output is written by hand:
	the interpreter is a dynamic target and answers null here.
**/
import haxe.ds.Option;

typedef Count = Int;

abstract Meters(Float) from Float to Float {}

abstract Id(Int) from Int to Int {}

enum abstract Color(Int) to Int {
	var Red = 1;
	var Blue = 2;
}

class Main {
	/** A typedef or an abstract reads like the type it stands for, and so does the gap a write leaves. **/
	static function named(counts:Array<Count>, meters:Array<Meters>, ids:Array<Id>, colors:Array<Color>, kinds:Array<Class<Main>>):Void {
		for (i in [5, -1])
			Sys.println('named $i ' + counts[i] + " " + ((meters[i] : Float) == 0.0) + " " + (ids[i] : Int) + " " + (colors[i] : Int));
		counts[2] = 7;
		meters[2] = 0.5;
		ids[2] = 8;
		colors[2] = Blue;
		Sys.println("gap " + counts[1] + " " + ((meters[1] : Float) == 0.0) + " " + (ids[1] : Int) + " " + (colors[1] : Int));
		Sys.println("class " + (kinds[0] == null) + (kinds[4] == null));
	}

	/** `None` is a value of the enum `Option`, not null: neither a read nor a gap may invent one. **/
	static function options(found:Array<Option<Int>>):Void {
		try {
			switch (found[9]) {
				case None:
					Sys.println("option none");
				case Some(v):
					Sys.println("option some " + v);
			}
		} catch (e:haxe.Exception) {
			Sys.println("option " + e.message);
		}
		try {
			found[3] = Some(1);
			Sys.println("option gap written");
		} catch (e:haxe.Exception) {
			Sys.println("option gap " + e.message);
		}
	}

	static function shared(ints:Array<Int>, floats:Array<Float>, flags:Array<Bool>):Void {
		for (i in [2, 40, -1])
			Sys.println('shared $i ' + ints[i] + " " + (floats[i] == 0.0) + " " + flags[i]);
	}

	static function grow(ints:Array<Int>, texts:Array<Float>):Void {
		ints[3] += 5;
		ints[5]++;
		++ints[6];
		texts[1] += 1.5;
		Sys.println(ints.join(",") + " " + texts.length + " " + (texts[1] == 1.5));
	}

	static function negativeWrite(ints:Array<Int>):Void {
		var threw = false;
		try {
			ints[-1] = 3;
		} catch (e:haxe.Exception) {
			threw = true;
		}
		Sys.println("negative write " + threw + " " + ints.length);
	}

	static function main() {
		shared([1, 2], [0.5, 1.5], [true, true]);
		var ints = [1, 2];
		var sum = 0;
		for (i in -2...5)
			sum += ints[i];
		Sys.println("local " + sum + " " + ints[9]);
		grow([1], []);
		var totals:Array<Int> = [];
		totals[2] += 4;
		Sys.println(totals.join(","));
		negativeWrite([1, 2]);
		named([1], [1.5], [2], [Red], [Main]);
		options([None]);
		var colors = [Red, Blue];
		Sys.println("local color " + (colors[1] : Int) + " " + (colors[2] : Int));
	}
}
