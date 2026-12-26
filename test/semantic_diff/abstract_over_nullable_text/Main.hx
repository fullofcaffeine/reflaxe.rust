abstract Maybe(Null<Int>) from Null<Int> to Null<Int> {}
abstract MS(Null<String>) from Null<String> {}
abstract MB(Null<Bool>) from Null<Bool> {}
enum Box { Hold(m:Maybe); }
enum Plain { HoldN(m:Null<Int>); }
class C { public var m:Maybe; public function new(m) this.m = m; public function toString() return "C(" + m + ")"; }
class Main {
  static function main() {
    var n:Maybe = null; var v:Maybe = 7;
    Sys.println(Std.string(HoldN(null))); Sys.println(Std.string(HoldN(7)));
    Sys.println(Std.string(Hold(n))); Sys.println(Std.string(Hold(v)));
    var pn:Array<Null<Int>> = [null, 7]; Sys.println(pn);
    var arr:Array<Maybe> = [n, v]; Sys.println(arr); Sys.println(arr.join("-")); Sys.println("" + arr); Sys.println(arr.toString());
    var mp:Map<String, Maybe> = ["a" => v]; Sys.println(mp);
    var r = { m: v, k: n }; Sys.println(r.m); Sys.println(Std.string(r.k));
    Sys.println(new C(n)); Sys.println(new C(v)); Sys.println("x" + n + v); 
    var s:Array<MS> = ["a", null]; Sys.println(s); var b:Array<MB> = [true, null]; Sys.println(b);
    var nested:Array<Array<Maybe>> = [[n], [v]]; Sys.println(nested);
    Sys.println(arr.indexOf(v)); Sys.println(arr.indexOf(n)); Sys.println(arr.contains(null)); Sys.println(n == v); Sys.println(v == arr[1]);
    var c = arr.copy(); c.reverse(); Sys.println(c[0] == 7); c.sort((x, y) -> (x == null ? -1 : (x : Null<Int>)) - (y == null ? -1 : (y : Null<Int>))); Sys.println(c[1] == 7);
  }
}
