class Base<T> {
  public var v:T; public var log:Array<String> = [];
  public function new(v:T, ?alt:T, n:Int = 3) { this.v = alt == null ? v : alt; log.push("base" + n); }
  public function give(x:Null<T>, ?y:T):String return "give " + Std.string(x) + " " + Std.string(y);
  public function twice(f:T->T):T return f(f(v));
}
class Mid<T> extends Base<T> {}
class Leaf extends Mid<String> {
  override public function give(x:Null<String>, ?y:String):String return super.give(x) + "|" + super.give(null, y) + "|" + super.give(x + "!", "y");
  override public function twice(f:String->String):String return super.twice(function(s) return f(s) + ".");
}
class Main {
  static function main() {
    var l = new Leaf("v"); Sys.println(l.v); Sys.println(l.log); Sys.println(l.give("x")); Sys.println(l.give(null, "z")); Sys.println(l.twice(function(s) return s + s));
    var l2 = new Leaf("v", "alt", 9); Sys.println(l2.v + " " + l2.log);
  }
}
