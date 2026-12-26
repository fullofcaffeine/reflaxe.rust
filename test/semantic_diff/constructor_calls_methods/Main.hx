abstract class Top { var log:Array<String> = []; public function new(n:Int) { start(n); plain(); if (n > 1) { for (i in 0...n) step(i); } var f = () -> plain(); f(); keep(plain); } abstract function start(n:Int):Void; function plain() log.push("top"); function step(i:Int) log.push("s" + i); function keep(f:Void->Void) f(); public function text() return log.join(" "); }
class Mid extends Top { public function new(n:Int) { super(n); again(this); } function start(n:Int) log.push("mid" + n); function again(m:Mid) { m.plain(); step(9); } }
class Low extends Mid { public function new() { super(2); } override function plain() { super.plain(); log.push("low"); } override function step(i:Int) { if (i > 0) super.step(i * 10); } }
class Gen<T> { public var items:Array<T> = []; public function new(v:T) { put(v); size(); } function put(v:T) items.push(v); function size() return items.length; }
class Two<T> extends Gen<T> { public function new(a:T, b:T) { super(a); put(b); } override function put(v:T) { super.put(v); super.put(v); } }
class Fixed extends Two<String> { public function new() super("x", "y"); }
class Main { static function main() { var a:Top = new Low(); Sys.println(a.text()); Sys.println(new Mid(1).text()); Sys.println(new Two(1, 2).items); Sys.println(new Fixed().items); } }
