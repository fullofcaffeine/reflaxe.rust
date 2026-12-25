// Fields of type `T` in objects whose `T` is nullable (haxe_rust-yo5t).
class Box<T> { public var v:T; public var w:Null<T>; public function new(v:T) this.v = v; public function put(x:T) v = x; }
class Sub<T> extends Box<T> { public function twice(x:T) { v = x; w = x; } }
class IntBox extends Box<Null<Int>> { public function clear() { v = null; v = 3; v = pick(); } function pick():Null<Int> return null; }
class Main {
  static function pick<T>(c:Bool, v:T):Null<T> return c ? v : null;
  static function main() {
    var b = new Box<Null<Int>>(1);
    b.v = 5; Sys.println(b.v); b.v = null; Sys.println(b.v); b.v = pick(true, 4); Sys.println(b.v); b.put(null); Sys.println(b.v); b.put(6); Sys.println(b.v);
    var s = new Sub<Null<Float>>(1.5); s.v = pick(false, 2.5); Sys.println(s.v); s.v = 2; Sys.println(s.v); s.twice(4.5); Sys.println(s.w); s.w = null; Sys.println(s.w);
    var i = new IntBox(4); Sys.println(i.v); i.clear(); Sys.println(i.v); i.v = pick(true, 9); Sys.println(i.v);
    var t = new Box<Null<String>>("a"); t.v = pick(false, "b"); Sys.println(t.v == null); t.v = "c"; Sys.println(t.v);
    var k = b.v = pick(true, 8); Sys.println(k + b.v);
    var u:Null<Int> = null; b.v = u; Sys.println(b.v);
  }
}
