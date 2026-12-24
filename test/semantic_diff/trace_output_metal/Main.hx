// trace prints the file and line first (haxe_rust-3kaz).
class P { public function new() {} public function toString() return "p"; }
class Main { static function main() { trace("x"); trace(1.5); trace(new P()); trace([1, 2]); trace(null); var n:Null<Int> = 3; trace(n); trace({a: 1}); trace("100% {done}");
 log("in"); haxe.Log.trace("direct", {fileName: "F.hx", lineNumber: 7, className: "C", methodName: "m"}); haxe.Log.trace("none", null); }
 static function log(s:String, ?pos:haxe.PosInfos) haxe.Log.trace(s, pos); }
