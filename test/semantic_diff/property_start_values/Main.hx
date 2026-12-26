class A { public var log:String = ""; public var x(default, set):Int = start(); public var y(default, set):Int = 7; public var z(get, set):Int; @:isVar public var w(get, set):String = "w" + start();
	static var seed = 4; static function start():Int return seed++;
	function set_x(v:Int):Int { log += "x" + v; return x = v; } function set_y(v:Int):Int { log += "y" + v; return y = v; } function get_z() return y; function set_z(v:Int):Int { log += "z" + v; return y = v; }
	function get_w():String { log += "gw"; return w; } function set_w(v:String):String { log += "w" + v; return w = v; }
	public function new(n:Int) { if (n > 1) x = n; y += 1; z = 3; w = w + "!"; } }
class B extends A { public var k(default, set):Int = 5; function set_k(v:Int):Int { log += "k" + v; return k = v * 2; } public function new() { super(2); k = 1; x++; } }
class C<T> extends B { public var t(default, set):Null<T> = null; function set_t(v:Null<T>):Null<T> { log += "t"; return t = v; } public function new(v:T) { super(); t = v; } }
class S { public static var p(default, set):Int = 3; static function set_p(v:Int):Int { Sys.println("set p " + v); return p = v + 1; } }
class Main { static function main() { for (a in [new A(1), new A(9), new B(), new C("q")]) Sys.println(a.log + " " + a.x + a.y + a.w); Sys.println(new B().k); Sys.println(new C(1).t); Sys.println(S.p); S.p = 8; Sys.println(S.p); } }
