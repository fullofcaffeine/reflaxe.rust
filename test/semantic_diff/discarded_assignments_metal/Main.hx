// Assignments whose value nobody reads: they must store the value once, without a copy (haxe_rust-yo5t).
class Node { public var next:Null<Node>; public var name:String; public function new(n) name = n; }
class Main {
  static function pick2<T>(c:Int, v:T):Null<T> { var r:Null<T> = null; if (c > 2) r = v; return r; }
  static function text(c:Int, a:String, n:Node):String {
    var s = "x"; var m = n;
    if (c > 1) s = a;
    if (c > 2) m = n.next; else m.next = n;
    switch (c) { case 1: s = a + "1"; case 2: s = a; default: n.name = s; }
    for (i in 0...c) s = a;
    while (c > 5) s = a;
    try s = a catch (e:haxe.Exception) s = n.name;
    var f = function(q:String) s = q;
    f(a);
    return s + m.name;
  }
  static function main() { Sys.println(pick2(0, 1)); Sys.println(pick2(3, "a")); Sys.println(text(2, "a", new Node("n"))); }
}
