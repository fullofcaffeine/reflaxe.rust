enum Shade {
	Dark;
	Light(level:Int);
}

class Main {
	static var kept:Null<Shade> = null;

	static function main() {
		var shade:Shade = null;
		shade = kept == null ? Dark : kept;
		Sys.println(shade);
	}
}
