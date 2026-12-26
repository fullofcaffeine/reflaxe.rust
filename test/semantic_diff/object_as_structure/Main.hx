class Pen { public var out = ""; public function new() {} public function text(x:Int, s:String):Int { out += x + s + ";"; return x + s.length; } }
class Main { static function use2(p:{function text(x:Int, s:String):Int;}) return p.text(2, "b"); static function loose(p) { p.text(3, "c"); return p.out; }
	static function main() { var p = new Pen(); Sys.println(use2(p)); Sys.println(loose(p)); } }
