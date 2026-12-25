enum Shade {
	Dark;
	Level(value:Int);
}

class Palette {
	var all:Array<Shade> = [Dark];

	public function new() {}

	public function has(index:Int):Bool
		return all[index] != null;

	public function add(shade:Shade):Array<Shade> {
		all.push(shade);
		return all;
	}
}

/** Asking whether an array has an element, and a write before its start. **/
class Main {
	static function named(all:Array<Shade>, index:Int):String
		return all[index] == null ? "none" : Std.string(all[index]);

	static function kind(all:Array<Shade>, index:Int):String
		return switch all[index] {
			case null: "null";
			case Dark: "dark";
			case Level(value): "level" + value;
		}

	static function main() {
		var shades:Array<Shade> = [Dark, Level(2)];
		Sys.println((shades[0] == null) + " " + (shades[5] == null) + " " + (shades[1] != null) + " " + (null != shades[9]));
		Sys.println(named(shades, 1) + " " + named(shades, 2) + " " + kind(shades, 0) + " " + kind(shades, 1));
		var palette = new Palette();
		Sys.println(palette.has(0) + " " + palette.has(1));
		Sys.println(palette.add(Level(1))[1] != null);
		var byName = ["k" => Dark];
		Sys.println((byName["k"] == null) + " " + (byName["z"] == null));
		var numbers = [1];
		try {
			numbers[-1] = 3;
		} catch (error:haxe.Exception) {
			Sys.println("before the start");
		}
		numbers[1] = 5;
		numbers[0] += 2;
		Sys.println(numbers);
	}
}
