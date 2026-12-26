import haxe.ds.Vector;
interface Brain { function think():String; }
class Dog implements Brain { var n:Int; public function new(n) this.n = n; public function think() return "bone" + n; }
class Main {
	static function calls(log:Array<String>, text:String):Int { log.push(text); return log.length; }
	static function main() {
		var full = Vector.fromArrayCopy(([new Dog(1), new Dog(2)] : Array<Brain>));
		Sys.println(full[1].think() + " " + full.length);
		var other:Vector<Brain> = full.copy();
		other[0] = new Dog(7);
		Sys.println(full[0].think() + " " + other[0].think() + " " + (full == other) + " " + (full[1] == other[1]));
		var same = new Vector<Brain>(3, (new Dog(9) : Brain));
		Sys.println(same.length + same[2].think() + " " + (same[0] == same[2]));
		var made = Vector.fromArrayCopy([3, 4]).map(n -> (new Dog(n) : Brain));
		Sys.println([for (brain in made.toArray()) brain.think()].join(","));
		var numbers = Vector.fromArrayCopy([5, 1, 4, 2, 3]);
		Vector.blit(numbers, 0, numbers, 1, 4);
		Sys.println(numbers.join(" "));
		Vector.blit(numbers, 1, numbers, 0, 4);
		Sys.println(numbers.join("-") + "|" + new Vector<Int>(0).join(","));
		var source = [1, 2];
		var kept = Vector.fromArrayCopy(source);
		source.push(3);
		var data = kept.toArray();
		data.push(4);
		Sys.println(kept.length + " " + source.length + " " + data.length);
		var gaps = new Vector<Null<Float>>(2);
		gaps[0] = 1.5;
		var again:Vector<Null<Float>> = gaps.copy();
		Sys.println((again[0] == 1.5) + " " + (again[1] == null) + " " + gaps.join(","));
		var log = [];
		var steps = new Vector(3, calls(log, "once"));
		Sys.println(steps.join(",") + " " + log.length);
		var zero = new Vector<Int>(2);
		zero.fill(6);
		Sys.println(zero[1]);
		var typed = Vector.fromArrayCopy([8, 9]);
		var untypedCopy = typed.copy();
		var first:Int = untypedCopy[0];
		Sys.println(first);
	}
}
