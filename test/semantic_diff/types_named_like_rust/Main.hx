enum Result { Ok(v:Int); Err(m:String); }
class Vec { public var items:Array<Int> = []; public var last:Null<Int>; public function new() {} public dynamic function add(v:Int):Vec { items.push(v); last = v; return this; } }
class Option { public var v:Null<Int>; public function new(v:Null<Int>) this.v = v; public function get():Null<Int> return v; public function toString():String return "Option " + v; }
class Main { static function main() {
	var r = Ok(3); Sys.println(switch (r) { case Ok(v): v; case Err(_): 0; }); Sys.println(r);
	Sys.println(new Vec().add(2).add(5).last);
	var o = new Option(4); Sys.println(o.get()); Sys.println(o); var d:Dynamic = o; Sys.println(d.v); d.v = 6; Sys.println(o.v); // dynamic-usage-guard: allow the program reads the fields of an untyped object
} }
