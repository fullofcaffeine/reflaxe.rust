interface Box<T> { function get():Null<T>; }
class One implements Box<String> { public function new() {} public function get():Null<String> return "one"; }
class Any_<T> implements Box<T> { var v:Null<T>; public function new(v:Null<T>) this.v = v; public function get():Null<T> return v; }
interface Texts extends Box<String> { function put(v:Null<String>):Void; }
class Held implements Texts { var v:Null<String>; public function new() {} public function put(v:Null<String>) this.v = v; public function get():Null<String> return v; }
class Count implements Box<Int> { public function new() {} public function get():Null<Int> return 3; }
class Maybe implements Box<Null<Int>> { public function new() {} public function get():Null<Int> return null; }
class Root<T> { public var item:Null<T>; public function new() {} public function take(v:Null<T>):Null<T> return v; public function first():Null<T> return item; }
class Leaf extends Root<String> { public function new() super(); override public function take(v:Null<String>):Null<String> return v == null ? "leaf null" : "leaf " + v; }
interface Named<T> { var label:Null<T>; var calc(get, set):Null<T>; }
class Tag implements Named<String> { public var label:Null<String>; public var calc(get, set):Null<String>; var raw:Null<String>; public function new() {} function get_calc() return raw; function set_calc(v) return raw = v; }
class Plain<T> { public var item:Null<T>; public function new() {} }
class Main { static function plain(v:Null<String>) { var p = new Plain<String>(); p.item = "a"; p.item += "b"; Sys.println(p.item); p.item = v; Sys.println(p.item == null); p.item = null; Sys.println(p.item); var k = new Plain<Null<Int>>(); k.item = null; Sys.println(k.item == null); k.item = 4; Sys.println(k.item + 1); } static function named(n:Named<String>) { Sys.println(n.label); n.label = "l"; Sys.println(n.label + n.calc); Sys.println(n.calc = "c"); Sys.println(n.calc.length); } static function texts(t:Texts) { Sys.println(t.get() == null); t.put("held"); Sys.println(t.get() + "!"); }
static function roots(r:Root<String>) { Sys.println(r.take(null)); Sys.println(r.take("x")); Sys.println(r.first()); r.item = "set"; r.item += "!"; Sys.println(r.item); Sys.println(r.first()); r.item = null; Sys.println(r.item == null); Sys.println(r.item = "w"); Sys.println((r.item = null) == null); }
static function num(b:Box<Int>) Sys.println(b.get()); static function none(b:Box<Null<Int>>) Sys.println(b.get() == null); static function show(b:Box<String>) { var x = b.get(); Sys.println("v=" + b.get() + x); } static function main() { plain(null); named(new Tag()); texts(new Held()); num(new Count()); none(new Maybe()); roots(new Leaf()); roots(new Root<String>()); var l = new Leaf(); Sys.println(l.take("y"));  show(new One()); show(new Any_<String>("two")); show(new Any_<String>(null));
var m:haxe.Constraints.IMap<Int, String> = [1 => "a"]; var y = m.get(1); Sys.println(y); Sys.println(m.get(2) == null); Sys.println(m.get(1).length); } }
