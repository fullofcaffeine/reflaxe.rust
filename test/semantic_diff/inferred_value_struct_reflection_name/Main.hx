/**
	Contract for inferred value structs (haxe_rust-bvhj): `Type.resolveClass` with a name computed at
	run time can find any class of the program, so the compiler cannot tell which classes it reaches.
	`Probe` has the shape of an inferred value struct and no other disqualifying use; it must stay an
	ordinary class with a runtime class entry, so the lookup finds it as the Haxe interpreter does.
**/
class Probe {
	public final x:Int;
	public final y:Int;

	public function new(x:Int, y:Int) {
		this.x = x;
		this.y = y;
	}

	public function sum():Int {
		return x + y;
	}
}

class Main {
	static function className(parts:Array<String>):String {
		return parts.join("");
	}

	static function main() {
		var probe = new Probe(2, 3);
		Sys.println("sum: " + probe.sum());
		var name = className(["Pro", "be"]);
		var found = Type.resolveClass(name);
		Sys.println("found: " + (found != null));
		if (found != null)
			Sys.println("name: " + Type.getClassName(found));
	}
}
