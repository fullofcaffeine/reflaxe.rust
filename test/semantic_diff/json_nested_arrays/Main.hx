class Main { static function main() {
	Sys.println(haxe.Json.stringify({a: [true, null]})); Sys.println(haxe.Json.stringify({a: [1, null]}));
	Sys.println(haxe.Json.stringify([1, 2], null, " ")); Sys.println(haxe.Json.stringify({a: [1, 2]}, null, " ")); Sys.println(haxe.Json.stringify({a: ["x"]}, null, " ")); Sys.println(haxe.Json.stringify({a: [true]}, null, " ")); Sys.println(haxe.Json.stringify({a: [{b: 1}]}, null, " "));
	Sys.println(haxe.Json.stringify([[[1, 2], [3]], []])); Sys.println(haxe.Json.stringify([[1, null], [2]], null, " "));
	Sys.println(haxe.Json.stringify({a: [[1, 2], null]}, (key, value) -> key == 1 ? "one" : value)); var records:Array<{?n:Int}> = [{n: 1}, null, {}]; Sys.println(haxe.Json.stringify({r: records})); Sys.println(haxe.Json.stringify(records, (key, value) -> key == "n" ? 5 : value)); Sys.println(haxe.Json.stringify([([] : Array<Null<String>>), ["x", null]]));
	var x:Null<Int> = null; x ??= 4; Sys.println(x); var y:Null<Int> = null; y = y == null ? 5 : y; Sys.println(y); var s:Null<String> = null; s ??= "t"; Sys.println(s);
} }
