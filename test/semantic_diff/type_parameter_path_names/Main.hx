import deep.pkg.Box;
import deep.pkg.Box.Reveal;
import deep.pkg.Box.T as DeepT;
import map.U as MapU;

private class Hidden {
	public final name:String;

	public function new(name:String) {
		this.name = name;
	}
}

/**
	Type parameters whose printed paths look like real classes.

	Haxe prints a method's type parameter `U` as `map.U` and a class's parameter `T` as
	`deep.pkg.Box.T`. The program also has real classes `map.U` and `deep.pkg.T`, and private classes
	named `Hidden` in two modules. Each name must keep its own Rust type.
**/
class Main {
	static function map<U>(item:U, describe:U->String):String {
		return describe(item);
	}

	static function pick<U>(useFirst:Bool, first:U, second:U):U {
		return useFirst ? first : second;
	}

	static function main():Void {
		var real = new MapU("real");
		Sys.println(map(3, number -> "n" + number));
		Sys.println(map(real, item -> item.label));
		Sys.println(pick(true, real, new MapU("other")).toString());
		Sys.println(pick(false, "first", "second"));
		Sys.println(pick(true, 2.5, 1.0));

		var box = new Box(new DeepT(4));
		var counted = box.map(item -> item.count * 10);
		var labelled = counted.map(count -> new MapU("box" + count));
		Sys.println(counted.value);
		Sys.println(labelled.value.toString());
		Sys.println(new Box("plain").map(text -> text.length).value);

		Sys.println(new Hidden("main hidden").name);
		Sys.println(Reveal.hidden(7));
	}
}
