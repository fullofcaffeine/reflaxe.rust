class Base<T> { public function new() {} public function give(x:T, ?y:T):String return Std.string(x) + " " + Std.string(y); }
class Kid extends Base<Array<Int>> {}
class Kid2<U> extends Base<Array<U>> {}
class Leaf extends Base<String> { override public function give(x:String, ?y:String):String return super.give(x) + super.give(x, null); }
class Main {
  static function main() {
    Sys.println(new Base<Array<Int>>().give([1]));
    Sys.println(new Base<String>().give("s"));
    try Sys.println(new Kid().give([3])) catch (e:Dynamic) Sys.println("threw " + e); // dynamic-usage-guard: allow any thrown value is printed
    try Sys.println(new Kid2<Int>().give([4])) catch (e:Dynamic) Sys.println("threw " + e); // dynamic-usage-guard: allow any thrown value is printed
    try Sys.println(new Leaf().give("a")) catch (e:Dynamic) Sys.println("threw " + e); // dynamic-usage-guard: allow any thrown value is printed
  }
}
