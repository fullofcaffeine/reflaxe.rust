class S<T> {
  public var value:T; public var w:Int;
  public function new(v:T, c:Bool) {
    w = 1;
    while (true) { if (c) break; c = true; }
    value = v;
  }
}
class N {
  public var w:Int;
  public function new(c:Bool) {
    w = 1;
    while (true) { if (c) break; c = true; }
  }
}
class S2<T> {
  public var value:T; public var w:Int;
  public function new(v:T, c:Int) {
    c += 2;
    value = v;
    w = c;
  }
}
class Main { static function main() { Sys.println(new S<Int>(1, false).value); Sys.println(new N(false).w); Sys.println(new S2<String>("a", 1).w); } }
