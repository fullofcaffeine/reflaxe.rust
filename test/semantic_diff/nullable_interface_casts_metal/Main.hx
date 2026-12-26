interface Named { function name():String; }
class Dog implements Named { public var n:String; public function new(n) { this.n = n; } public function name() return n; }
class Main {
  static function main() {
    var o:Null<Named> = null;
    var p:Null<Named> = new Dog("p");
    var a:Named = new Dog("a");
    o = a;
    Sys.println(o.name());
    o = (cast p : Named);
    Sys.println(o.name());
    var q:Null<Named> = null;
    q = cast p;
    Sys.println(q.name());
  }
}
