// Fields of an enum type that take a nullable value (haxe_rust-oqxs).
interface Named { function name():String; }
class N implements Named { public function new() {} public function name():String return "n"; }
enum Wrap { One(n:Named); Two(w:Wrap); }
class Hold { public var w:Wrap; public function new(w:Null<Wrap>) this.w = w; }
class Kid extends Hold { public var v:Wrap; public function new(w:Null<Wrap>) { super(w); this.v = w; } }
class Main { static function show(w:Wrap):String return switch (w) { case null: "null"; case One(n): n.name(); case Two(x): "two " + show(x); };
 static function main() { var none:Null<Wrap> = null; var some:Null<Wrap> = Two(One(new N())); var h = new Hold(some); Sys.println(show(h.w)); h.w = none; Sys.println(show(h.w)); h.w = some; Sys.println(show(h.w)); Sys.println(show(new Hold(null).w)); var k = new Kid(none); Sys.println(show(k.v)); k.v = some; Sys.println(show(k.v)); } }
