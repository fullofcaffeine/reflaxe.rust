enum Shade { Dark; Light(n:Int); }
class P { public var v = 4; public function new() {} }
interface Named { function name():String; }
class N implements Named { public function new() {} public function name() return "n"; }
/** `var n:Int; try { n = f(); }`: the variable is assigned inside the `try`. **/
class Main {
	static function face():String { var i:Named; var o:Null<Int>; var r:{a:Int}; try { i = new N(); o = 4; r = {a: 1}; } catch (e:Dynamic) { return "z"; } return i.name() + o + r.a; } // dynamic-usage-guard: allow the test catches any value
	static function num(s:String):Int { var n:Int; try { n = Std.parseInt(s); if (n > 5) throw "big"; } catch (e:String) { n = -1; } return n; }
	static function fun(ok:Bool):Int { var f:Void->Int; try { f = () -> 3; if (!ok) throw "x"; } catch (e:String) { throw "bad " + e; } return f(); }
	static function obj():Int { var p:P; try { p = new P(); } catch (e:Dynamic) { p = null; } return p.v; } // dynamic-usage-guard: allow the test catches any value
	static function text():String { var t:String; try { t = "a"; } catch (e:Dynamic) { return "c"; } return t; } // dynamic-usage-guard: allow the test catches any value
	static function shade(b:Bool):Shade { var s:Shade; try { if (b) throw "l"; s = Dark; } catch (e:String) { s = Light(2); } return s; }
	static function arr():Int { var a:Array<Int>; try { a = [1, 2]; } catch (e:Dynamic) { return 0; } return a.length; } // dynamic-usage-guard: allow the test catches any value
	static function main() { Sys.println(num("3") + num("8")); Sys.println(fun(true)); try fun(false) catch (e:String) Sys.println(e); Sys.println(obj()); Sys.println(text()); Sys.println(Std.string(shade(true)) + shade(false)); Sys.println(arr()); Sys.println(face()); }
}
