enum Color { Red; Rgb(r:Int); }
class Chain<T> { public var a:T; public function new(v:T, flag:Bool) { if (flag) a = v; else a = v; } }
class Pick<T> { public var a:T; public var b:T; public function new(v:T, w:T, n:Int) { count(); switch (n) { case 0: a = v; b = w; case 1: a = w; b = v; default: throw "bad"; } } var n:Int = 0; function count():Void n++; }
class Calm<T> { public var p:T; public var n:Int; public function new() { n = 3; } }
class Kid<T> extends Calm<T> { public function new(v:T) { super(); p = v; } }
class Main { static function main() { var c = new Chain(Rgb(2), true); Sys.println(c.a); var p = new Pick(Red, Rgb(1), 1); Sys.println(p.a); Sys.println(p.b); Sys.println(new Kid(Rgb(4)).p); try { new Pick(Red, Red, 5); } catch (e:String) Sys.println(e); } }
