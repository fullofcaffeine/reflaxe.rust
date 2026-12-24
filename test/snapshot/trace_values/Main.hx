/** `trace` with several values. Haxe's interpreter omits the space after each comma that its library writes. **/
class Main {
	static function main() {
		var names = ["x", "y"];
		trace("point", 1, 2.5, names, null);
	}
}
