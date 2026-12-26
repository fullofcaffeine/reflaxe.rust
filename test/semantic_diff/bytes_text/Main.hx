import haxe.io.Bytes;
enum Msg { Raw(b:Bytes); Many(l:Array<Bytes>); Opt(b:Null<Bytes>); }
enum Hold<K, V> { Of(v:V); Pair(k:K, v:V); }
class Main { static function show<T>(t:T):String return Std.string(t);
 static function main() { var b = Bytes.ofString("hi"); Sys.println(b.toString()); Sys.println(Std.string(b)); Sys.println("" + b); Sys.println(Raw(b)); Sys.println(Many([b, b])); Sys.println(Opt(null)); var o:Hold<Int, Bytes> = Of(b); Sys.println(o); Sys.println([b]); Sys.println(show(b)); Sys.println(show([b])); var d:Dynamic = b; // dynamic-usage-guard: allow the test prints an untyped value
  Sys.println(d); Sys.println({b: b}); Sys.println(Pair([1, 2], [b])); } }
