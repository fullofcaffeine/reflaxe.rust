import haxe.ds.Vector;

enum Shade {
	Dark;
	Light;
}

class Main {
	static function main() {
		var shades = new Vector<Shade>(2);
		shades[0] = Dark;
	}
}
