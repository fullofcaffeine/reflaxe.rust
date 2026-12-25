class Pt { var tags:Map<String, Int>; public function new(x) tags = ["one" => x]; }
class Main {
	static function write(v:Dynamic) Sys.println(haxe.Json.stringify(v)); // dynamic-usage-guard: allow the program writes any value as JSON
	static function main() {
		Sys.println(haxe.Json.stringify(["k" => 1]));
		Sys.println(haxe.Json.stringify({m: ["k" => [1, 2]]}));
		Sys.println(haxe.Json.stringify(["p" => new Pt(1)]));
		write(["a" => "b"]); write(new Map<String, Float>()); write(["n" => (null : Null<Int>)]); write(["in" => ["deep" => true]]);
		Sys.println(haxe.Json.stringify(["k" => 1], (key, value) -> key == "k" ? 7 : value));
	}
}
