class Main {
 static function main() {
  var d:Dynamic = [1, 2, 3]; // dynamic-usage-guard: allow the program compares untyped values with Haxe
  var it:Dynamic = d.iterator(); while (it.hasNext()) Sys.println(it.next()); // dynamic-usage-guard: allow the program compares untyped values with Haxe
  var v:Iterator<Dynamic> = d.iterator(); for (x in v) Sys.println(x); // dynamic-usage-guard: allow the program compares untyped values with Haxe
  var kv:Dynamic = d.keyValueIterator(); while (kv.hasNext()) { var e:Dynamic = kv.next(); Sys.println(e.key + "=" + e.value); } // dynamic-usage-guard: allow the program compares untyped values with Haxe
  var s:Dynamic = ["a"]; var l:Iterator<Dynamic> = s.iterator(); for (x in l) Sys.println(x); // dynamic-usage-guard: allow the program compares untyped values with Haxe
  var e:Dynamic = []; Sys.println(e.iterator().hasNext()); // dynamic-usage-guard: allow the program compares untyped values with Haxe
  try { var n:Dynamic = null; n.iterator(); } catch (x:Dynamic) Sys.println("caught"); // dynamic-usage-guard: allow the program compares untyped values with Haxe
 }
}
