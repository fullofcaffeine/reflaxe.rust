enum Shade { Dark; Light(n:Int); }
enum Node { If(then:Node, otherwise:Node); Text(s:String); }
enum Cell<T> { Full(v:T); Empty; }
enum Plain { A; B(p:Plain); }
class Box { public var shade:Shade; public var late:Shade; public var set:Plain; public function new() { set = A; init(); } function init() late = Dark; }
interface Pick { function get():Shade; }
class NoPick implements Pick { public function new() {} public function get():Shade return null; }
class Main {
 static var kept:Shade;
 static function pick(b:Bool):Shade return b ? Dark : null;
 static function opt(?s:Shade):Bool return s == null;
 static function isNull<T>(v:T):Bool return v == null;
 static function none<T>():T return null;
 static function caught(f:Void->Dynamic):Void try Sys.println(f()) catch (e:Dynamic) Sys.println("caught " + e); // dynamic-usage-guard: allow the program compares untyped values with Haxe
 static function main() {
  var s:Shade = null; Sys.println(s == null); s = Light(1); Sys.println(s == null); Sys.println(null != s);
  var b = new Box(); Sys.println(b.shade == null); Sys.println(b.late); Sys.println(b.set); Sys.println(b.set == null);
  Sys.println(pick(false)); Sys.println(pick(true)); Sys.println("t " + pick(false));
  Sys.println(switch (pick(false)) { case null: "none"; case Dark: "dark"; case Light(_): "light"; });
  Sys.println(switch (pick(true)) { case null: "none"; case Dark: "dark"; case Light(_): "light"; });
  caught(() -> switch (pick(false)) { case Dark: 1; case Light(n): n; });
  caught(() -> switch (pick(false)) { case Dark: 1; default: 2; });
  caught(() -> Type.enumIndex(pick(false)));
  caught(() -> pick(false).getName());
  var d:Dynamic = pick(false); var back:Shade = d; Sys.println((d == null) + " " + (back == null)); // dynamic-usage-guard: allow the program compares untyped values with Haxe
  d = pick(true); back = d; Sys.println((d == null) + " " + back);
  switch (If(Text("a"), null)) { case If(_, o): Sys.println(o == null ? "no else" : "else"); case _: }
  switch (If(Text("a"), Text("b"))) { case If(t, o): Sys.println(Std.string(t) + o); case _: }
  var a:Array<Shade> = [null, Dark]; Sys.println(a.join(",")); a[4] = Dark; Sys.println(a); Sys.println(a[9] == null); Sys.println(a.indexOf(null));
  var m = new Map<String, Shade>(); m.set("k", null); Sys.println(m.get("k") == null); Sys.println(m.exists("k")); Sys.println(m.get("z") == null);
  var f:Void->Shade = new NoPick().get; Sys.println(f() == null);
  Sys.println(opt()); Sys.println(opt(null)); Sys.println(opt(Dark)); Sys.println(opt(pick(false)));
  var c:Cell<Int> = null; Sys.println(c == null); c = Full(3); Sys.println(c);
  Sys.println(isNull(pick(false))); Sys.println(isNull(pick(true)));
  var n:Null<Shade> = pick(false); Sys.println(n == null); n = Dark; Sys.println(n); var q:Shade = n; Sys.println(q == Dark);
  Sys.println(Type.enumEq(pick(false), null)); Sys.println(Type.enumEq(pick(false), Dark)); Sys.println(pick(false) == pick(true));
  Sys.println(Type.getEnumConstructs(Shade)); Sys.println(Std.isOfType(pick(false), Shade));
  Sys.println(kept == null); kept = Dark; Sys.println(kept);
  var r = {s: pick(false), t: (null : Shade)}; Sys.println(r.s == null); Sys.println(r.t == null);
  var g:Shade = none(); Sys.println(g == null);
  var l:Shade = null; for (i in 0...2) { if (l != null) Sys.println("again " + l); l = Light(i); }
 }
}
