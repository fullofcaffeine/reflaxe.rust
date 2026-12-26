enum abstract Mode(String) to String { var Fast = "fast"; var Slow = "slow"; }
class Main {
	static final map:Map<String, String> = ["a" => "size", "b" => "name", "c" => "zip"];
	static function a(k:String):String return switch (map[k]) { case "size": "S"; case "name": "N"; case null: "none"; case s: "?" + s; }
	static function b(v:Null<String>):String { switch (v) { case "size" | "name": return "known"; case null: return "none"; default: return v + "!"; } }
	static function c(v:Null<String>):Int return switch (v) { case "size": 1; case _: 0; }
	static function d(v:Null<Mode>):String return switch (v) { case Fast: "f"; case Slow: "s"; case null: "-"; }
	static function e(v:Null<String>, w:String):String return switch [v, w] { case [null, _]: "n"; case ["size", "x"]: "sx"; case [q, "y"]: q + "y"; case _: "o"; }
	static function f(v:Null<String>):String { if (v == null) return "early"; return switch (v) { case "size": "S"; case t: t.toUpperCase(); } }
	static function main() {
		for (k in ["a", "b", "c", "d"]) { var v = map[k]; Sys.println(a(k) + b(v) + c(v) + e(v, "x") + e(v, "y") + f(v)); }
		Sys.println(d(Fast) + d(Slow) + d(null));
	}
}
