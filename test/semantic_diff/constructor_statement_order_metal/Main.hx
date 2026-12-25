class Log { public static var n = 0; public static function note(s:String):Int { n++; Sys.println(s + n); return n; } }
class B<T> {
  public var b:Int; public var value:T; public var a:Int;
  public function new(v:T) {
    var k = Log.note("pre");
    a = Log.note("a");
    b = Log.note("b");
    value = v;
  }
}
class B2<T> {
  public var b:Int; public var value:T; public var a:Int;
  public function new(v:T) {
    a = Log.note("a");
    b = Log.note("b");
    value = v;
  }
}
class B3 {
  public var b:Int; public var a:Int;
  public function new() {
    a = Log.note("a");
    b = Log.note("b");
  }
}
class Main { static function main() { var x = new B<Int>(1); Sys.println(x.a + " " + x.b); var y = new B2<Int>(1); Sys.println(y.a + " " + y.b); var z = new B3(); var t = new Twice(); Sys.println(t.first + " " + t.between + " " + t.last); Sys.println(z.a + " " + z.b); } }
