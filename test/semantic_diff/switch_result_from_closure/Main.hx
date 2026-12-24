enum Shade { Dark; Light(n:Int); }
class Main {
 static function pick(b:Bool):Shade return b ? Dark : Light(1);
 static function show(f:Void->Dynamic):Void Sys.println(f()); // dynamic-usage-guard: allow the program compares untyped values with Haxe
 static function put(d:Dynamic):Void Sys.println(d); // dynamic-usage-guard: allow the program compares untyped values with Haxe
 static function give():Dynamic return switch (pick(false)) { case Dark: 1; case Light(n): n + 1; }; // dynamic-usage-guard: allow the program compares untyped values with Haxe
 static function main() {
  show(() -> switch (pick(false)) { case Dark: 1; case Light(n): n; });
  show(function() { return switch (pick(true)) { case Dark: "a"; case Light(n): "b" + n; }; });
  show(() -> { var s = pick(false); switch (s) { case Dark: 1.5; case Light(n): n; } });
  put(switch (pick(false)) { case Dark: 1; case Light(n): n; });
  var d:Dynamic = switch (pick(false)) { case Dark: 1; case Light(n): n; }; Sys.println(d); // dynamic-usage-guard: allow the program compares untyped values with Haxe
  d = switch (pick(true)) { case Dark: 7; case Light(n): n; }; Sys.println(d);
  Sys.println(give());
  Sys.println([switch (pick(false)) { case Dark: 1; case Light(n): n; }]);
  var i:Int = switch (pick(false)) { case Dark: 1; case Light(n): n; }; put(i);
 }
}
