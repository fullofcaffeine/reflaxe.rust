class Pen { public var out = ""; public function new() {} public function text(x:Int, s:String):Int { out += x + s + ";"; return x + s.length; } }
interface Shape { function draw(p:Pen, x:Int):Void; }
class Base { public function new() {} public function draw(p:Pen, x:Int):Void p.text(x, "base"); public function sum(a:Array<Int>):Int return a.length; }
class Dot extends Base { override function draw(p, x) { p.text(x, "dot"); p.out += "|"; } override function sum(a:Array<Int>) { var t = 0; for (v in a) t += v; return t + a.length; } }
class Two extends Dot { override function draw(p, x) { var n = p.text(x, "two"); super.draw(p, n); } }
class Sq implements Shape { public function new() {} public function draw(p, x) p.text(x + 1, "sq"); }
class Tree { public final kids:Array<Tree> = []; public final name:String; public function new(n, ?k:Array<Tree>) { name = n; if (k != null) for (x in k) kids.push(x); } public function label(s:String):String return name + s; public function visit(v:Visitor):Void { v.enter(this, 0); for (k in kids) k.visit(v); } }
class Visitor { public function new() {} public function enter(t:Tree, depth:Int):Void {} }
class Names extends Visitor { public var out = ""; override function enter(t, depth) { var s:String = t.label("x"); out += s + StringTools.hex(depth); } }
class Main { static function loose(p) { p.text(3, "c"); p.out += "?"; return p.out; } static function main() { var p = new Pen(); var all:Array<Base> = [new Base(), new Dot(), new Two()]; for (b in all) b.draw(p, 1); var s:Shape = new Sq(); s.draw(p, 4); new Dot().draw(p, 9); Sys.println(p.out + all[1].sum([1, 2])); Sys.println(loose(p)); var n = new Names(); new Tree("a", [new Tree("b"), new Tree("c", [new Tree("d")])]).visit(n); Sys.println(n.out); } }
