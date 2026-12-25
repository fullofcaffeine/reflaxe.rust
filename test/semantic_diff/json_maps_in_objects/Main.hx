// Maps that reach JSON only through a class field, a record field, a generic class or an untyped value.
class Settings { public var values:Map<String, Int> = ["a" => 1]; public var names:Map<String, Array<String>> = ["n" => ["x", "y"]]; public function new() {} }
class Box<T> { public var held:T; public function new(held:T) this.held = held; }
class Main {
	static function anyJson(value:Dynamic):String return haxe.Json.stringify(value); // dynamic-usage-guard: allow any value as JSON
	static function main() {
		Sys.println(haxe.Json.stringify(new Settings()));
		Sys.println(haxe.Json.stringify({m: ["k" => true]}));
		Sys.println(haxe.Json.stringify(new Box(["b" => 2.5])));
		Sys.println(haxe.Json.stringify([["z" => "text"]]));
		Sys.println(anyJson(["u" => 1]));
	}
}
