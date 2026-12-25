class Send { public var n:Int = 1; public function new() {} }
class Clone extends Send { public var c:Array<String> = ["a"]; public function new() super(); }
class Some { public var x:Null<Float> = 1.5; public function new() {} public function opt(?y:Float):Null<Float> return y == null ? x : y; }
class Default { public var s:String = "d"; public function new() {} }
class Iterator_ { public function new() {} }
class Main { static function main() {
	var s:Send = new Clone(); Sys.println(s.n); Sys.println(new Clone().c[0]); Sys.println(new Some().opt()); Sys.println(new Some().opt(2)); Sys.println(new Default().s);
	var d:Dynamic = new Default(); d.s = "e"; Sys.println(d.s); // dynamic-usage-guard: allow the program reads the fields of an untyped object
} }
