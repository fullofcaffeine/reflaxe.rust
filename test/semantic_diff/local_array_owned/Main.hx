/**
	Local arrays that never get a second name may be stored as a plain Rust `Vec` (haxe_rust-wmo1).
	Every observable result must stay the same as Haxe's, for arrays that stay local and for arrays that
	escape (alias, argument, closure, return), which keep shared reference semantics.
**/
@:rustStruct final class Point {
	public final x:Int;
	public final y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}
}

class Main {
	static function sum(values:Array<Int>):Int {
		var total = 0;
		for (value in values)
			total += value;
		return total;
	}

	static function makeShared():Array<Int> {
		var made = [1, 2];
		made.push(3);
		return made;
	}

	static function owned():Void {
		// Empty literal, push, index read and write, length.
		var values = [];
		for (i in 0...5)
			values.push(i * i);
		values[1] = 100;
		Sys.println(values[0] + values[1] + values[4]);
		Sys.println(values.length);

		// Push result.
		var pushed = [7];
		var newLength = pushed.push(8);
		Sys.println(newLength);

		// Literal and comprehension.
		var literal = [3, 1, 4, 1, 5];
		var squares = [for (n in literal) n * n];
		var total = 0;
		for (s in squares)
			total += s;
		Sys.println(total);

		// Write past the end fills the gap; reads of the gap through Null<Int> give null.
		var gaps:Array<Null<Int>> = [1];
		gaps[3] = 4;
		Sys.println(gaps.length);
		var gap:Null<Int> = gaps[2];
		Sys.println(gap == null ? "null" : "value");
		Sys.println(gaps[3]);

		// Out-of-range read through Null<Int>.
		var maybe:Array<Null<Int>> = [5];
		var outside:Null<Int> = maybe[9];
		Sys.println(outside == null ? "null" : "value");

		// Push during for-in follows Haxe's live length.
		var growing = [1, 2, 3];
		var visited = 0;
		for (g in growing) {
			visited += g;
			if (growing.length < 6)
				growing.push(g * 10);
		}
		Sys.println(visited);
		Sys.println(growing.length);

		// String and struct elements.
		var words = ["alpha", "beta"];
		words.push("gamma");
		words[0] = "delta";
		Sys.println(words[0] + words[2] + words.length);

		var points = [for (i in 0...3) new Point(i, i * 2)];
		points[1] = new Point(10, 20);
		var acc = 0;
		for (p in points)
			acc += p.x + p.y;
		Sys.println(acc);
	}

	static function escaping():Void {
		// An alias shares the array.
		var shared = [1, 2];
		var alias = shared;
		alias.push(3);
		Sys.println(shared.length);

		// Passing the array to a function.
		var passed = [4, 5, 6];
		Sys.println(sum(passed));

		// A closure that reads the array observes later pushes.
		var captured = [1];
		var count = function() return captured.length;
		captured.push(2);
		Sys.println(count());

		// A returned array.
		var returned = makeShared();
		returned.push(4);
		Sys.println(returned.length);

		// Reference comparison.
		var first = [1];
		var second = first;
		Sys.println(first == second ? "same" : "different");
	}

	static function main() {
		owned();
		escaping();
	}
}
