// The class is the only way a map gets into the JSON text.
class Settings { public var values:Map<String, Int> = ["a" => 1]; public function new() {} }
class Main { static function main() { Sys.println(haxe.Json.stringify(new Settings())); var other = ["q" => Main.main]; Sys.println(other.exists("q")); } }
